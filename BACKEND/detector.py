# import cv2
# from ultralytics import YOLO

# # ─── Arabic MAP ───
# AR_LABEL = {
#     "person": "شخص", "chair": "كرسي", "bench": "مقعد",
#     "table": "طاولة", "dining table": "طاولة",
#     "car": "سيارة", "bicycle": "دراجة", "motorcycle": "دراجة نارية",
#     "sofa": "كنبة", "bed": "سرير", "potted plant": "نبتة",
#     "suitcase": "حقيبة سفر", "backpack": "حقيبة ظهر", "handbag": "حقيبة",
#     "bottle": "قارورة", "refrigerator": "ثلاجة", "tv": "تلفاز",
# }
# AR_SIDE  = {"center": "قدّامك", "left": "يسارك", "right": "يمينك"}
# AR_LEVEL = {"near": "قريب", "medium": "متوسّط", "far": "بعيد"}

# # ─── English MAP (جديد للـ passive فقط) ───
# EN_LABEL = {
#     "person": "person", "chair": "chair", "bench": "bench",
#     "table": "table", "dining table": "table",
#     "car": "car", "bicycle": "bicycle", "motorcycle": "motorcycle",
#     "sofa": "sofa", "bed": "bed", "potted plant": "plant",
#     "suitcase": "suitcase", "backpack": "backpack", "handbag": "handbag",
#     "bottle": "bottle", "refrigerator": "fridge", "tv": "TV",
# }
# EN_SIDE  = {"center": "ahead", "left": "to your left", "right": "to your right"}
# EN_LEVEL = {"near": "near", "medium": "medium", "far": "far"}

# OBSTACLE   = set(AR_LABEL.keys())
# SIDE_COLOR = {"left": (255, 0, 0), "center": (0, 255, 255), "right": (0, 0, 255)}

# # ─── HyperParameters ───
# FLOOR_Y     = 0.70
# CENTER_WIN  = (0.23, 0.72)
# LEFT_MAX    = 0.23
# RIGHT_MIN   = 0.72
# CENTER_FRAC = 0.30
# MID_TOL     = 0.0
# PATH_WEIGHT = 0.35  # (للـoverlay فقط)

# # Manual override from Flutter — None = auto
# _MANUAL_ZONES = None  # dict: {center_min, center_max, left_max, right_min, floor_y, center_frac?}

# def load_model(path: str = "yolov8m.pt"):
#     return YOLO(path)

# def set_manual_zones(center_min: float, center_max: float,
#                      left_max: float, right_min: float,
#                      floor_y: float, center_frac: float = None):
#     """Sets the values manually (overrides auto until changed again)."""
#     global _MANUAL_ZONES
#     _MANUAL_ZONES = {
#         "center_min": float(center_min),
#         "center_max": float(center_max),
#         "left_max":   float(left_max),
#         "right_min":  float(right_min),
#         "floor_y":    float(floor_y),
#     }
#     if center_frac is not None:
#         _MANUAL_ZONES["center_frac"] = float(center_frac)

# def clear_manual_zones():
#     """Cancel manual setting and return to auto."""
#     global _MANUAL_ZONES
#     _MANUAL_ZONES = None

# def get_current_zones():
#     """For ACK/debug via backend."""
#     return {
#         "center_min": CENTER_WIN[0],
#         "center_max": CENTER_WIN[1],
#         "left_max":   LEFT_MAX,
#         "right_min":  RIGHT_MIN,
#         "floor_y":    FLOOR_Y,
#         "center_frac": CENTER_FRAC,
#     }

# def _frac_overlap(a1, a2, b1, b2):
#     """Fraction of overlap between [a1,a2] and [b1,b2]."""
#     ov = max(0.0, min(a2, b2) - max(a1, b1))
#     return ov / max(1e-6, (a2 - a1))

# def _apply_zones_from_manual_or_auto(aspect: float):
#     """Use manual zones if set, otherwise choose auto by aspect."""
#     global CENTER_WIN, LEFT_MAX, RIGHT_MIN, FLOOR_Y, CENTER_FRAC
#     if _MANUAL_ZONES:
#         CENTER_WIN  = (_MANUAL_ZONES["center_min"], _MANUAL_ZONES["center_max"])
#         LEFT_MAX    = _MANUAL_ZONES["left_max"]
#         RIGHT_MIN   = _MANUAL_ZONES["right_min"]
#         FLOOR_Y     = _MANUAL_ZONES["floor_y"]
#         if "center_frac" in _MANUAL_ZONES:
#             CENTER_FRAC = _MANUAL_ZONES["center_frac"]
#         return

#     if aspect < 1.5:                 # 4:3
#         CENTER_WIN  = (0.32, 0.68)
#         LEFT_MAX, RIGHT_MIN = 0.48, 0.52
#         CENTER_FRAC = 0.28
#     else:                            # 16:9
#         CENTER_WIN  = (0.34, 0.66)
#         LEFT_MAX, RIGHT_MIN = 0.47, 0.53
#         CENTER_FRAC = 0.30
#     FLOOR_Y = 0.60

# def _side_by_zones(x1, x2, w):
#     fx1, fx2 = x1 / w, x2 / w
#     xc       = 0.5 * (fx1 + fx2)
#     if abs(xc - 0.5) <= MID_TOL:
#         return "center"
#     if _frac_overlap(fx1, fx2, *CENTER_WIN) >= CENTER_FRAC:
#         return "center"
#     lfrac = _frac_overlap(fx1, fx2, 0.0, LEFT_MAX)
#     rfrac = _frac_overlap(fx1, fx2, RIGHT_MIN, 1.0)
#     return "left" if lfrac >= rfrac else "right"

# # ─── صياغة عربية ───
# def _summarize_brief_ar(ranked, top_k: int):
#     if not ranked:
#         return ""
#     take = ranked[:max(1, min(top_k, 3))]
#     phrases = []
#     for _, lab, lvl, sd in take:
#         label_ar = AR_LABEL.get(lab, lab)
#         side_ar  = AR_SIDE.get(sd, "قدّامك")
#         level_ar = AR_LEVEL.get(lvl, "متوسّط")
#         phrases.append(f"{side_ar} {label_ar} {level_ar}")
#     if len(phrases) == 1: return phrases[0] + "."
#     if len(phrases) == 2: return f"{phrases[0]}، و{phrases[1]}."
#     return f"{phrases[0]}، و{phrases[1]}، و{phrases[2]}."

# def _summarize_brief_en(ranked, top_k: int):
#     if not ranked:
#         return ""
#     take = ranked[:max(1, min(top_k, 3))]
#     phrases = []
#     for _, lab, lvl, sd in take:
#         label_en = EN_LABEL.get(lab, lab)
#         side_en  = EN_SIDE.get(sd, "ahead")
#         level_en = EN_LEVEL.get(lvl, "medium")
#         phrases.append(f"{side_en} {label_en} {level_en}")
#     if len(phrases) == 1: return phrases[0] + "."
#     if len(phrases) == 2: return f"{phrases[0]}, and {phrases[1]}."
#     return f"{phrases[0]}, {phrases[1]}, and {phrases[2]}."

# def detect_and_rank(frame, model, *, device="cpu", imgsz=640, conf=0.35, top_k: int = 3, locale: str = "ar"):
#     """
#     output → (annotated_frame, summary_text)
#     summary_text: جملة موجزة بالعربي أو الإنجليزي حسب locale.
#     """
#     h, w = frame.shape[:2]
#     _apply_zones_from_manual_or_auto(w / h)

#     res = model(frame, imgsz=imgsz, conf=conf, device=device, verbose=False)[0]
#     ranked = []   # (dscore, label, level, side)

#     if res.boxes is not None:
#         for box in res.boxes:
#             x1, y1, x2, y2 = map(int, box.xyxy[0])
#             label = model.names[int(box.cls[0])]
#             if label not in OBSTACLE:
#                 continue

#             bottom = y2 / h
#             if bottom < FLOOR_Y:
#                 continue

#             height_r   = (y2 - y1) / h
#             floor_norm = (bottom - FLOOR_Y) / (1 - FLOOR_Y + 1e-6)

#             dscore     = 0.7 * height_r + 0.3 * floor_norm
#             level      = "near" if dscore >= 0.70 else "medium" if dscore >= 0.40 else "far"
#             side       = _side_by_zones(x1, x2, w)

#             ranked.append((dscore, label, level, side))

#     ranked.sort(key=lambda t: -t[0])

#     loc = (locale or "ar").lower()
#     if loc.startswith("en"):
#         summary = _summarize_brief_en(ranked, top_k)
#     else:
#         summary = _summarize_brief_ar(ranked, top_k)

#     # (نفس السابق) overlay عربي كما هو
#     for idx, (_, lab, lvl, sd) in enumerate(ranked[:max(1, min(top_k, 3))]):
#         cv2.putText(frame,
#                     f"{AR_LABEL.get(lab, lab)}-{AR_LEVEL[lvl]}",
#                     (10, 30 + 22 * idx),
#                     cv2.FONT_HERSHEY_SIMPLEX, 0.6,
#                     SIDE_COLOR.get(sd, (0, 255, 0)), 2)

#     return frame, summary



import cv2
from ultralytics import YOLO

# ─── Arabic MAP ───
AR_LABEL = {
    "person": "شخص", "chair": "كرسي", "bench": "مقعد",
    "table": "طاولة", "dining table": "طاولة",
    "car": "سيارة", "bicycle": "درّاجة", "motorcycle": "درّاجة نارية",
    "sofa": "كنبة", "bed": "سرير", "potted plant": "نبتة",
    "suitcase": "حقيبة سفر", "backpack": "حقيبة ظهر", "handbag": "حقيبة",
    "bottle": "قارورة", "refrigerator": "ثلاجة", "tv": "تلفاز",
}
AR_SIDE  = {"center": "قدّامك", "left": "يسارك", "right": "يمينك"}
AR_LEVEL = {"near": "قريب", "medium": "متوسّط", "far": "بعيد"}

# ─── English MAP (for passive) ───
EN_LABEL = {
    "person": "person", "chair": "chair", "bench": "bench",
    "table": "table", "dining table": "table",
    "car": "car", "bicycle": "bicycle", "motorcycle": "motorcycle",
    "sofa": "sofa", "bed": "bed", "potted plant": "plant",
    "suitcase": "suitcase", "backpack": "backpack", "handbag": "handbag",
    "bottle": "bottle", "refrigerator": "fridge", "tv": "TV",
}
EN_SIDE  = {"center": "ahead", "left": "to your left", "right": "to your right"}
EN_LEVEL = {"near": "near", "medium": "medium", "far": "far"}

OBSTACLE   = set(AR_LABEL.keys())
SIDE_COLOR = {"left": (255, 0, 0), "center": (0, 255, 255), "right": (0, 0, 255)}

# ─── HyperParameters ───
FLOOR_Y     = 0.70
CENTER_WIN  = (0.23, 0.72)
LEFT_MAX    = 0.23
RIGHT_MIN   = 0.72
CENTER_FRAC = 0.30
MID_TOL     = 0.0
PATH_WEIGHT = 0.35  # (overlay only)

# Manual override from Flutter — None = auto
_MANUAL_ZONES = None  # dict: {center_min, center_max, left_max, right_min, floor_y, center_frac?}

def load_model(path: str = "yolov8m.pt"):
    return YOLO(path)

def set_manual_zones(center_min: float, center_max: float,
                     left_max: float, right_min: float,
                     floor_y: float, center_frac: float = None):
    """Sets the values manually (overrides auto until changed again)."""
    global _MANUAL_ZONES
    _MANUAL_ZONES = {
        "center_min": float(center_min),
        "center_max": float(center_max),
        "left_max":   float(left_max),
        "right_min":  float(right_min),
        "floor_y":    float(floor_y),
    }
    if center_frac is not None:
        _MANUAL_ZONES["center_frac"] = float(center_frac)

def clear_manual_zones():
    """Cancel manual setting and return to auto."""
    global _MANUAL_ZONES
    _MANUAL_ZONES = None

def get_current_zones():
    """For ACK/debug via backend."""
    return {
        "center_min": CENTER_WIN[0],
        "center_max": CENTER_WIN[1],
        "left_max":   LEFT_MAX,
        "right_min":  RIGHT_MIN,
        "floor_y":    FLOOR_Y,
        "center_frac": CENTER_FRAC,
    }

def _frac_overlap(a1, a2, b1, b2):
    """Fraction of overlap between [a1,a2] and [b1,b2]."""
    ov = max(0.0, min(a2, b2) - max(a1, b1))
    return ov / max(1e-6, (a2 - a1))

def _apply_zones_from_manual_or_auto(aspect: float):
    """Use manual zones if set, otherwise choose auto by aspect."""
    global CENTER_WIN, LEFT_MAX, RIGHT_MIN, FLOOR_Y, CENTER_FRAC
    if _MANUAL_ZONES:
        CENTER_WIN  = (_MANUAL_ZONES["center_min"], _MANUAL_ZONES["center_max"])
        LEFT_MAX    = _MANUAL_ZONES["left_max"]
        RIGHT_MIN   = _MANUAL_ZONES["right_min"]
        FLOOR_Y     = _MANUAL_ZONES["floor_y"]
        if "center_frac" in _MANUAL_ZONES:
            CENTER_FRAC = _MANUAL_ZONES["center_frac"]
        return

    if aspect < 1.5:                 # 4:3
        CENTER_WIN  = (0.32, 0.68)
        LEFT_MAX, RIGHT_MIN = 0.48, 0.52
        CENTER_FRAC = 0.28
    else:                            # 16:9
        CENTER_WIN  = (0.34, 0.66)
        LEFT_MAX, RIGHT_MIN = 0.47, 0.53
        CENTER_FRAC = 0.30
    FLOOR_Y = 0.60

def _side_by_zones(x1, x2, w):
    fx1, fx2 = x1 / w, x2 / w
    xc       = 0.5 * (fx1 + fx2)
    if abs(xc - 0.5) <= MID_TOL:
        return "center"
    if _frac_overlap(fx1, fx2, *CENTER_WIN) >= CENTER_FRAC:
        return "center"
    lfrac = _frac_overlap(fx1, fx2, 0.0, LEFT_MAX)
    rfrac = _frac_overlap(fx1, fx2, RIGHT_MIN, 1.0)
    return "left" if lfrac >= rfrac else "right"

# ─── Arabic summary ───
def _summarize_brief_ar(ranked, top_k: int):
    if not ranked:
        return ""
    take = ranked[:max(1, min(top_k, 3))]
    phrases = []
    for _, lab, lvl, sd in take:
        label_ar = AR_LABEL.get(lab, lab)
        side_ar  = AR_SIDE.get(sd, "قدّامك")
        level_ar = AR_LEVEL.get(lvl, "متوسّط")
        phrases.append(f"{side_ar} {label_ar} {level_ar}")
    if len(phrases) == 1: return phrases[0] + "."
    if len(phrases) == 2: return f"{phrases[0]}، و{phrases[1]}."
    return f"{phrases[0]}، و{phrases[1]}، و{phrases[2]}."

# ─── English summary ───
def _summarize_brief_en(ranked, top_k: int):
    if not ranked:
        return ""
    take = ranked[:max(1, min(top_k, 3))]
    phrases = []
    for _, lab, lvl, sd in take:
        label_en = EN_LABEL.get(lab, lab)
        side_en  = EN_SIDE.get(sd, "ahead")
        level_en = EN_LEVEL.get(lvl, "medium")
        phrases.append(f"{side_en} {label_en} {level_en}")
    if len(phrases) == 1: return phrases[0] + "."
    if len(phrases) == 2: return f"{phrases[0]}, and {phrases[1]}."
    return f"{phrases[0]}, {phrases[1]}, and {phrases[2]}."

def detect_and_rank(
    frame, model, *, device="cpu", imgsz=640, conf=0.35, top_k: int = 3, locale: str = "ar"
):
    """
    Returns:
      (annotated_frame, summary_text)
    The summary and the overlay language match the `locale`.
    """
    h, w = frame.shape[:2]
    _apply_zones_from_manual_or_auto(w / h)

    res = model(frame, imgsz=imgsz, conf=conf, device=device, verbose=False)[0]
    ranked = []   # (dscore, label, level, side)

    if res.boxes is not None:
        for box in res.boxes:
            x1, y1, x2, y2 = map(int, box.xyxy[0])
            label = model.names[int(box.cls[0])]
            if label not in OBSTACLE:
                continue

            bottom = y2 / h
            if bottom < FLOOR_Y:
                continue

            height_r   = (y2 - y1) / h
            floor_norm = (bottom - FLOOR_Y) / (1 - FLOOR_Y + 1e-6)

            dscore     = 0.7 * height_r + 0.3 * floor_norm
            level      = "near" if dscore >= 0.70 else "medium" if dscore >= 0.40 else "far"
            side       = _side_by_zones(x1, x2, w)

            ranked.append((dscore, label, level, side))

    ranked.sort(key=lambda t: -t[0])

    # Pick language resources
    loc = (locale or "ar").lower()
    is_en = loc.startswith("en")
    label_map = EN_LABEL if is_en else AR_LABEL
    level_map = EN_LEVEL if is_en else AR_LEVEL

    # Summary
    if is_en:
        summary = _summarize_brief_en(ranked, top_k)
    else:
        summary = _summarize_brief_ar(ranked, top_k)

    # Overlay in the same language as summary
    for idx, (_, lab, lvl, sd) in enumerate(ranked[:max(1, min(top_k, 3))]):
        cv2.putText(
            frame,
            f"{label_map.get(lab, lab)}-{level_map.get(lvl, lvl)}",
            (10, 30 + 22 * idx),
            cv2.FONT_HERSHEY_SIMPLEX, 0.6,
            SIDE_COLOR.get(sd, (0, 255, 0)), 2
        )

    return frame, summary