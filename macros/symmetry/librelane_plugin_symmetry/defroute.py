"""
Pure-Python helpers for point-symmetric (180 degree rotation) routing.

Parses regular-net routing from a DEF ``NETS`` section into primitive elements
(wire segments, vias, patches), rotates them around a center point, turns them
into rectangles and checks rectangle sets for spacing conflicts. Nothing in here
depends on OpenROAD, so it can be unit-tested anywhere; ``sym_odb.py`` feeds the
results into OpenDB's ``dbWireEncoder``.

All coordinates are integers in DEF database units. The rotation center is
passed doubled (``cx2 = 2 * cx``, ``cy2 = 2 * cy``) so that centers on half-DBU
positions stay exact.
"""

from dataclasses import dataclass
from typing import Callable, Dict, Iterable, List, Optional, Tuple

ORIENTS = {"N", "S", "E", "W", "FN", "FS", "FE", "FW"}
WIRE_TYPES = {"ROUTED", "FIXED", "COVER", "NOSHIELD"}


class DefRouteError(Exception):
    pass


# --------------------------------------------------------------------------- #
# Elements
# --------------------------------------------------------------------------- #
@dataclass(frozen=True)
class Seg:
    """Wire segment on ``layer`` between two points; ``e1``/``e2`` are explicit
    end extensions or ``None`` for the default (half the wire width)."""

    layer: str
    x1: int
    y1: int
    x2: int
    y2: int
    e1: Optional[int] = None
    e2: Optional[int] = None

    def normalized(self) -> "Seg":
        if (self.x1, self.y1) <= (self.x2, self.y2):
            return self
        return Seg(self.layer, self.x2, self.y2, self.x1, self.y1, self.e2, self.e1)


@dataclass(frozen=True)
class Via:
    """Via ``name`` at (x, y), entered from routing layer ``layer``."""

    layer: str
    name: str
    x: int
    y: int


@dataclass(frozen=True)
class Patch:
    """DEF ``RECT`` patch: rectangle (dx1, dy1, dx2, dy2) relative to (x, y)."""

    layer: str
    x: int
    y: int
    dx1: int
    dy1: int
    dx2: int
    dy2: int


Element = object  # Seg | Via | Patch
Rect = Tuple[int, int, int, int]


# --------------------------------------------------------------------------- #
# DEF parsing
# --------------------------------------------------------------------------- #
def _tokenize(text: str) -> List[str]:
    return text.replace("(", " ( ").replace(")", " ) ").split()


def _unescape(name: str) -> str:
    return name.replace("\\", "")


def _section(text: str, name: str) -> str:
    lines = text.splitlines()
    start = None
    for i, line in enumerate(lines):
        stripped = line.strip()
        if start is None and stripped.startswith(name + " ") and stripped.endswith(";"):
            start = i + 1
        elif start is not None and stripped == f"END {name}":
            return "\n".join(lines[start:i])
    return ""


def parse_net_routes(
    def_text: str,
    via_layers: Callable[[str], Tuple[str, str]],
    section: str = "NETS",
) -> Dict[str, List[Element]]:
    """
    Returns ``{net_name: [elements]}`` for every net in ``section`` that carries
    regular routing. ``via_layers(name)`` must return the (bottom, top) routing
    layer names of a via, so that the current layer can be tracked along a path.
    """
    tokens = _tokenize(_section(def_text, section))
    nets: Dict[str, List[Element]] = {}
    i = 0
    n = len(tokens)
    while i < n:
        if tokens[i] != "-":
            i += 1
            continue
        name = _unescape(tokens[i + 1])
        i += 2
        elements: List[Element] = []
        # find end of this net statement
        j = i
        while j < n and tokens[j] != ";":
            j += 1
        body = tokens[i:j]
        i = j + 1
        k = 0
        while k < len(body):
            if body[k] == "+" and k + 1 < len(body) and body[k + 1] in WIRE_TYPES:
                k = _parse_wiring(body, k + 2, elements, via_layers, name)
            else:
                k += 1
        if elements:
            nets[name] = elements
    return nets


def _parse_wiring(body, k, elements, via_layers, net) -> int:
    """Parses one ``+ ROUTED ...`` statement (with its ``NEW`` paths)."""
    while k < len(body):
        layer = body[k]
        k += 1
        # optional path modifiers
        while k < len(body) and body[k] in ("TAPER", "TAPERRULE", "STYLE", "MASK"):
            if body[k] == "TAPER":
                k += 1
            elif body[k] == "STYLE":
                raise DefRouteError(f"{net}: STYLE wiring is not supported")
            else:
                k += 2
        cur_layer = layer
        prev: Optional[Tuple[int, int, Optional[int]]] = None
        while k < len(body) and body[k] not in ("NEW", "+"):
            tok = body[k]
            if tok == "(":
                close = body.index(")", k)
                vals = body[k + 1 : close]
                k = close + 1
                if len(vals) not in (2, 3):
                    raise DefRouteError(f"{net}: malformed point {vals}")
                x = prev[0] if vals[0] == "*" else int(vals[0])
                y = prev[1] if vals[1] == "*" else int(vals[1])
                ext = int(vals[2]) if len(vals) == 3 else None
                if prev is None and (vals[0] == "*" or vals[1] == "*"):
                    raise DefRouteError(f"{net}: '*' in first point of a path")
                if prev is not None and (x, y) != (prev[0], prev[1]):
                    if x != prev[0] and y != prev[1]:
                        raise DefRouteError(f"{net}: non-Manhattan segment")
                    elements.append(
                        Seg(cur_layer, prev[0], prev[1], x, y, prev[2], ext)
                    )
                prev = (x, y, ext)
            elif tok == "RECT":
                if prev is None:
                    raise DefRouteError(f"{net}: RECT without a point")
                close = body.index(")", k + 1)
                vals = [int(v) for v in body[k + 2 : close]]
                if len(vals) != 4:
                    raise DefRouteError(f"{net}: malformed RECT")
                elements.append(Patch(cur_layer, prev[0], prev[1], *vals))
                k = close + 1
            elif tok == "VIRTUAL":
                raise DefRouteError(f"{net}: VIRTUAL wiring is not supported")
            elif tok == "MASK":
                k += 2
            else:
                # via name, optionally followed by an orientation
                if prev is None:
                    raise DefRouteError(f"{net}: via {tok} without a point")
                k += 1
                if k < len(body) and body[k] in ORIENTS:
                    if body[k] != "N":
                        raise DefRouteError(
                            f"{net}: rotated via instance ({tok} {body[k]}) is not supported"
                        )
                    k += 1
                elements.append(Via(cur_layer, tok, prev[0], prev[1]))
                bottom, top = via_layers(tok)
                if cur_layer == bottom:
                    cur_layer = top
                elif cur_layer == top:
                    cur_layer = bottom
                else:
                    raise DefRouteError(
                        f"{net}: via {tok} ({bottom}/{top}) does not touch {cur_layer}"
                    )
                prev = (prev[0], prev[1], None)
        if k < len(body) and body[k] == "NEW":
            k += 1
            continue
        return k
    return k


# --------------------------------------------------------------------------- #
# Transformations
# --------------------------------------------------------------------------- #
def rotate(element: Element, cx2: int, cy2: int) -> Element:
    """180 degree rotation around (cx2/2, cy2/2)."""
    if isinstance(element, Seg):
        return Seg(
            element.layer,
            cx2 - element.x1,
            cy2 - element.y1,
            cx2 - element.x2,
            cy2 - element.y2,
            element.e1,
            element.e2,
        )
    if isinstance(element, Via):
        return Via(element.layer, element.name, cx2 - element.x, cy2 - element.y)
    if isinstance(element, Patch):
        return Patch(
            element.layer,
            cx2 - element.x,
            cy2 - element.y,
            -element.dx2,
            -element.dy2,
            -element.dx1,
            -element.dy1,
        )
    raise TypeError(element)


def rotate_rect(rect: Rect, cx2: int, cy2: int) -> Rect:
    x1, y1, x2, y2 = rect
    return (cx2 - x2, cy2 - y2, cx2 - x1, cy2 - y1)


def rotate_all(elements: Iterable[Element], cx2: int, cy2: int) -> List[Element]:
    return [rotate(e, cx2, cy2) for e in elements]


# --------------------------------------------------------------------------- #
# Geometry
# --------------------------------------------------------------------------- #
def element_rects(
    element: Element,
    layer_width: Callable[[str], int],
    via_boxes: Callable[[str], List[Tuple[str, Rect]]],
) -> List[Tuple[str, Rect]]:
    """Returns [(layer, rect)] covered by an element."""
    if isinstance(element, Seg):
        w = layer_width(element.layer)
        hw = w // 2
        s = element.normalized()
        e1 = hw if s.e1 is None else s.e1
        e2 = hw if s.e2 is None else s.e2
        if s.y1 == s.y2:  # horizontal
            return [(s.layer, (s.x1 - e1, s.y1 - hw, s.x2 + e2, s.y1 + (w - hw)))]
        return [(s.layer, (s.x1 - hw, s.y1 - e1, s.x1 + (w - hw), s.y2 + e2))]
    if isinstance(element, Via):
        return [
            (layer, (element.x + r[0], element.y + r[1], element.x + r[2], element.y + r[3]))
            for layer, r in via_boxes(element.name)
        ]
    if isinstance(element, Patch):
        return [
            (
                element.layer,
                (
                    element.x + element.dx1,
                    element.y + element.dy1,
                    element.x + element.dx2,
                    element.y + element.dy2,
                ),
            )
        ]
    raise TypeError(element)


def rects_of(elements, layer_width, via_boxes) -> List[Tuple[str, Rect]]:
    out: List[Tuple[str, Rect]] = []
    for e in elements:
        out.extend(element_rects(e, layer_width, via_boxes))
    return out


def via_is_point_symmetric(boxes: List[Tuple[str, Rect]]) -> bool:
    a = sorted(boxes)
    b = sorted((layer, (-r[2], -r[3], -r[0], -r[1])) for layer, r in boxes)
    return a == b


def _gap(a: Rect, b: Rect) -> Tuple[int, int]:
    gx = max(0, b[0] - a[2], a[0] - b[2])
    gy = max(0, b[1] - a[3], a[1] - b[3])
    return gx, gy


def too_close(a: Rect, b: Rect, spacing: int) -> bool:
    """True if a and b overlap/touch or are closer than ``spacing``
    (euclidean corner-to-corner distance, as for min-spacing rules)."""
    gx, gy = _gap(a, b)
    if gx == 0 and gy == 0:
        return True
    if gx == 0 or gy == 0:
        return max(gx, gy) < spacing
    return gx * gx + gy * gy < spacing * spacing


def find_conflicts(
    rects_a: List[Tuple[str, Rect]],
    rects_b: List[Tuple[str, Rect]],
    spacing: Callable[[str], int],
) -> List[Tuple[str, Rect, Rect]]:
    """All pairs (layer, ra, rb) on the same layer that violate ``spacing``."""
    by_layer: Dict[str, List[Rect]] = {}
    for layer, r in rects_b:
        by_layer.setdefault(layer, []).append(r)
    conflicts = []
    for layer, ra in rects_a:
        s = spacing(layer)
        for rb in by_layer.get(layer, []):
            if too_close(ra, rb, s):
                conflicts.append((layer, ra, rb))
    return conflicts


def merge_rects(rects: Iterable[Tuple[str, Rect]]) -> Dict[str, List[Rect]]:
    """Canonical per-layer rectangle sets (exact duplicates removed). Used to
    compare a net with the rotated copy of its partner independent of how the
    DEF writer splits paths."""
    out: Dict[str, set] = {}
    for layer, r in rects:
        out.setdefault(layer, set()).add(r)
    return {k: sorted(v) for k, v in out.items()}


def _covered_cells(rects: List[Rect], xs: List[int], ys: List[int]) -> set:
    xi = {v: i for i, v in enumerate(xs)}
    yi = {v: i for i, v in enumerate(ys)}
    cells = set()
    for r in rects:
        for a in range(xi[r[0]], xi[r[2]]):
            for b in range(yi[r[1]], yi[r[3]]):
                cells.add((a, b))
    return cells


def same_geometry(
    rects_a: Iterable[Tuple[str, Rect]], rects_b: Iterable[Tuple[str, Rect]]
) -> bool:
    """True if two rectangle sets cover exactly the same area on every layer
    (coordinate compression on a common grid; fine for the small nets inside a
    PUF cell)."""
    a = merge_rects(rects_a)
    b = merge_rects(rects_b)
    if set(a) != set(b):
        return False
    for layer in a:
        both = a[layer] + b[layer]
        xs = sorted({v for r in both for v in (r[0], r[2])})
        ys = sorted({v for r in both for v in (r[1], r[3])})
        if _covered_cells(a[layer], xs, ys) != _covered_cells(b[layer], xs, ys):
            return False
    return True
