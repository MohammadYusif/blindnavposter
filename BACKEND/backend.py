import os, io, json, base64, asyncio, cv2, torch
from fastapi import FastAPI, WebSocket
from starlette.websockets import WebSocketDisconnect
from ultralytics import YOLO
from dotenv import load_dotenv
from openai import AsyncOpenAI
import numpy as np
from detector import (
    detect_and_rank, load_model,
    set_manual_zones, get_current_zones
)

load_dotenv()
client = AsyncOpenAI(api_key=os.getenv("OPENAI_API_KEY"))
app    = FastAPI()

# ───── YOLO ─────
DEVICE = "mps" if torch.backends.mps.is_available() else "cpu"
yolo   = load_model()

# ──────────────────────────────────
async def _img_b64(image_bytes: bytes) -> str:
    def _work():
        import PIL.Image as Image, io as _io
        img = Image.open(_io.BytesIO(image_bytes)).convert("RGB")
        img = img.resize((320,240))
        buf = _io.BytesIO(); img.save(buf, format="JPEG", quality=40)
        return base64.b64encode(buf.getvalue()).decode()
    return await asyncio.to_thread(_work)

# ======= ACTIVE (GPT-4o) =========================================
@app.websocket("/ws/active")
async def ws_active(ws: WebSocket):
    await ws.accept()

    # INITIAL prompt state
    prompt_state = {
        "text_ar": "صف المشهد بإيجاز شديد.",
        "text_en": "Briefly describe the scene.",
        "locale": "ar",      # "ar" | "en"
        "style":  "short",   # "short" | "medium" | "long"
    }

    def _system_msg(locale: str, style: str) -> str:
        if locale == "ar":
            if style == "medium":
                return ("أنت مساعد للمكفوفين. أجب بجملة قصيرة لا تتجاوز 15 كلمة، "
                        "تركّز على أهم معلومة واتجاه (يمين/يسار/أمام). إذا كان هناك سؤال محدد فأجب عليه مباشرة.")
            if style == "long":
                return ("أنت مساعد للمكفوفين. أجب بجملة أو جملتين موجزتين، "
                        "تركّز على أهم معلومة واتجاه (يمين/يسار/أمام). إذا كان هناك سؤال محدد فأجب عليه مباشرة.")
            return ("أنت مساعد قصير للمكفوفين. أجب بجملة واحدة فقط (7–9 كلمات) "
                    "تركّز على أهم معلومة واتجاه (يمين/يسار/أمام). إذا كان هناك سؤال محدد فأجب عليه مباشرة.")
        else:
            if style == "medium":
                return ("You are an assistant for blind users. Reply in one short sentence (≤15 words), "
                        "focus on the key fact and direction (left/right/center). If user asked a question, answer it directly.")
            if style == "long":
                return ("You are an assistant for blind users. Reply in one or two concise sentences, "
                        "focus on the key fact and direction (left/right/center). If the user asked a question, answer it directly.")
            return ("You are a concise assistant for blind users. Reply with exactly one short sentence (~7–9 words), "
                    "focusing on the most important fact and direction (left/right/center). If the user asked a specific question, answer it directly.")

    try:
        while True:
            message = await ws.receive()
            mtype = message["type"]

            if mtype == "websocket.disconnect":
                break

            
            if mtype == "websocket.receive" and message.get("text") is not None:
                try:
                    payload = json.loads(message["text"])

                    if payload.get("type") == "prompt":
                        txt = (payload.get("text") or "").strip()
                        loc = (payload.get("locale") or "ar").lower()
                        prompt_state["locale"] = "ar" if loc.startswith("ar") else "en"
                        if txt:
                            prompt_state["text_ar"] = txt
                            prompt_state["text_en"] = txt
                        else:
                            prompt_state["text_ar"] = "صف المشهد بإيجاز شديد."
                            prompt_state["text_en"] = "Briefly describe the scene."
                        await ws.send_text(json.dumps({"type": "ack", "ok": True}))
                        continue

                    
                    if payload.get("type") == "settings":
                        act = payload.get("active") or {}
                        if "style" in act:
                            v = str(act["style"]).lower()
                            if v in ("short","medium","long"):
                                prompt_state["style"] = v
                        if "locale" in act:
                            v = str(act["locale"]).lower()
                            prompt_state["locale"] = "ar" if v.startswith("ar") else "en"
                        await ws.send_text(json.dumps({"type": "settings_ack", "active": prompt_state}))
                        continue

                except Exception:
                    pass
      

            if mtype == "websocket.receive" and message.get("bytes") is not None:
                img_bytes = message["bytes"]
                if not img_bytes:
                    continue

                img_b64 = await _img_b64(img_bytes)
                loc = prompt_state["locale"]
                user_text = prompt_state["text_ar"] if loc == "ar" else prompt_state["text_en"]
                system_msg = _system_msg(loc, prompt_state["style"])

                stream = await client.chat.completions.create(
                    model="gpt-4o",
                    stream=True,
                    temperature=0.2,
                    max_tokens=64,
                    messages=[
                        {"role":"system", "content": system_msg},
                        {"role":"user", "content":[
                            {"type":"text","text": user_text},
                            {"type":"image_url","image_url":{"url":f"data:image/jpeg;base64,{img_b64}"}}]
                        },
                    ],
                )

                buf = ""
                async for ch in stream:
                    piece = getattr(ch.choices[0].delta, "content", None)
                    if not piece:
                        continue
                    buf += piece
                    if any(buf.endswith(p) for p in ("؟","!",".")) or len(buf.split())>=24:
                        await ws.send_text(json.dumps({"type":"partial","text":buf.strip()}))
                        break
                await ws.send_text(json.dumps({"type":"done"}))
                continue

    except WebSocketDisconnect:
        return

# # ======= PASSIVE (YOLO) ==========================================
# @app.websocket("/ws/passive")
# async def ws_passive(ws: WebSocket):
#     await ws.accept()

#     # PASSIVE settings
#     passive_conf   = 0.30
#     passive_top_k  = 3

#     try:
#         while True:
#             message = await ws.receive()
#             mtype = message["type"]

#             if mtype == "websocket.disconnect":
#                 break

#             if mtype == "websocket.receive":
#                 # 1) Zones
#                 if message.get("text") is not None:
#                     try:
#                         payload = json.loads(message["text"])

#                         if payload.get("type") in ("zones", "set_zones"):
#                             set_manual_zones(
#                                 payload["center_min"],
#                                 payload["center_max"],
#                                 payload["left_max"],
#                                 payload["right_min"],
#                                 payload["floor_y"],
#                             )
#                             await ws.send_text(json.dumps({
#                                 "type": "zones_ack",
#                                 "zones": get_current_zones()
#                             }))
#                             continue

#                         if payload.get("type") == "settings":
#                             pas = payload.get("passive") or {}
#                             if "conf" in pas:
#                                 try:
#                                     passive_conf = float(pas["conf"])
#                                 except Exception:
#                                     pass
#                             if "max_items" in pas:
#                                 try:
#                                     v = int(pas["max_items"])
#                                     if 1 <= v <= 3:
#                                         passive_top_k = v
#                                 except Exception:
#                                     pass
#                             await ws.send_text(json.dumps({
#                                 "type": "settings_ack",
#                                 "passive": {"conf": passive_conf, "max_items": passive_top_k}
#                             }))
#                             continue

#                     except Exception as e:
#                         await ws.send_text(json.dumps({"type":"error","msg":str(e)}))
#                         continue

#                 # 2) Image bytes
#                 if message.get("bytes") is not None:
#                     img_bytes = message["bytes"]
#                     nparr = np.frombuffer(img_bytes, np.uint8)
#                     frame = cv2.imdecode(nparr, cv2.IMREAD_COLOR)
#                     if frame is None:
#                         continue

#                     _, summary = detect_and_rank(
#                         frame, yolo, device=DEVICE, imgsz=640,
#                         conf=passive_conf, top_k=passive_top_k
#                     )
#                     if summary:
#                         await ws.send_text(json.dumps({"type":"partial","text":summary}))
#                     await ws.send_text(json.dumps({"type":"done"}))
#                     continue

#     except WebSocketDisconnect:
#         return



# ======= PASSIVE (YOLO) ==========================================
@app.websocket("/ws/passive")
async def ws_passive(ws: WebSocket):
    await ws.accept()

    # PASSIVE settings
    passive_conf   = 0.30
    passive_top_k  = 3
    passive_locale = "ar"   # <-- default locale; will be overridden by settings

    try:
        while True:
            message = await ws.receive()
            mtype = message["type"]

            if mtype == "websocket.disconnect":
                break

            if mtype == "websocket.receive":
                # 1) Zones / Settings
                if message.get("text") is not None:
                    try:
                        payload = json.loads(message["text"])

                        if payload.get("type") in ("zones", "set_zones"):
                            set_manual_zones(
                                payload["center_min"],
                                payload["center_max"],
                                payload["left_max"],
                                payload["right_min"],
                                payload["floor_y"],
                            )
                            await ws.send_text(json.dumps({
                                "type": "zones_ack",
                                "zones": get_current_zones()
                            }))
                            continue

                        if payload.get("type") == "settings":
                            pas = payload.get("passive") or {}
                            if "conf" in pas:
                                try:
                                    passive_conf = float(pas["conf"])
                                except Exception:
                                    pass
                            if "max_items" in pas:
                                try:
                                    v = int(pas["max_items"])
                                    if 1 <= v <= 3:
                                        passive_top_k = v
                                except Exception:
                                    pass
                            # NEW: read locale
                            if "locale" in pas:
                                v = str(pas["locale"]).lower()
                                passive_locale = "en" if v.startswith("en") else "ar"

                            await ws.send_text(json.dumps({
                                "type": "settings_ack",
                                "passive": {
                                    "conf": passive_conf,
                                    "max_items": passive_top_k,
                                    "locale": passive_locale,   # echo back for debugging
                                }
                            }))
                            continue

                    except Exception as e:
                        await ws.send_text(json.dumps({"type":"error","msg":str(e)}))
                        continue

                # 2) Image bytes
                if message.get("bytes") is not None:
                    img_bytes = message["bytes"]
                    nparr = np.frombuffer(img_bytes, np.uint8)
                    frame = cv2.imdecode(nparr, cv2.IMREAD_COLOR)
                    if frame is None:
                        continue

                    # NEW: pass locale through
                    _, summary = detect_and_rank(
                        frame, yolo, device=DEVICE, imgsz=640,
                        conf=passive_conf, top_k=passive_top_k, locale=passive_locale
                    )
                    if summary:
                        await ws.send_text(json.dumps({"type":"partial","text":summary}))
                    await ws.send_text(json.dumps({"type":"done"}))
                    continue

    except WebSocketDisconnect:
        return