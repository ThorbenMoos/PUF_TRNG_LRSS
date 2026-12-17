"""
OpenDB side of the point-symmetric (C2) placement and routing flow.

Runs inside ``openroad -python`` like LibreLane's own odbpy scripts. Sub-commands:

* ``place``  - places SYM_INSTANCES pairs (partner = 180 degree rotation of the
               representative around the die center), re-places well taps in
               symmetric pairs, places SYM_PORTS pin pairs, adds a routing
               keep-out around the center and checks that the whole environment
               (instances, rows, tracks, PDN, obstructions) is point-symmetric.
* ``plan``   - derives the net pairs from the instance/port pairs and the
               routing order.
* ``hide``   - marks every unrouted signal net except one representative as
               special, so that GRT/DRT route only the representative.
* ``mirror`` - un-hides the nets, rotates the representative's routing onto its
               partner and freezes both as FIXED wiring (the detailed router
               keeps FIXED wires untouched). If the rotated copy would clash
               with the original, the representative is unrouted and symmetric
               obstructions are added around the clash for a retry.
* ``verify`` - removes the helper obstructions, checks that every partner
               net is exactly the rotated copy of its representative, checks
               the spacing between all routed nets (independent of DRT) and
               releases the frozen nets as ROUTED (OpenROAD's antenna check
               and other post-route steps expect routed nets to be ROUTED).
"""

import json
import math
import os
import sys
import tempfile
from decimal import Decimal

from reader import click, click_odb

import odb

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import defroute as dr  # noqa: E402

ROT180 = {"R0": "R180", "R180": "R0", "MX": "MY", "MY": "MX"}
FLIPX = {"R0": "MY", "MY": "R0", "MX": "R180", "R180": "MX"}
ROW_ALLOWED = {"R0": {"R0", "MY"}, "MX": {"MX", "R180"}}
LEF2OA = {"N": "R0", "S": "R180", "FN": "MY", "FS": "MX"}
SUPPLY = {"POWER", "GROUND"}


def _static(cls: str, method: str):
    fn = getattr(odb, f"{cls}_{method}", None)
    if fn is None:
        fn = getattr(getattr(odb, cls), method)
    return fn


def _box(b):
    return (b.xMin(), b.yMin(), b.xMax(), b.yMax())


def _norm(name: str) -> str:
    return name.replace("\\", "")


class Ctx(object):
    def __init__(self, reader):
        self.reader = reader
        self.block = reader.block
        self.tech = reader.tech
        self.db = reader.db
        self.cfg = reader.config or {}
        self.dbu = self.block.getDbUnitsPerMicron()
        die = self.block.getDieArea()
        self.die = _box(die)
        self.cx2 = die.xMin() + die.xMax()
        self.cy2 = die.yMin() + die.yMax()
        self.errors = []
        self.warnings = []
        self._via_cache = {}
        self.strict = bool(self.cfg.get("SYM_STRICT", True))

    # --- messages --------------------------------------------------------- #
    def err(self, msg):
        print(f"[ERROR] {msg}", file=sys.stderr)
        self.errors.append(msg)

    def warn(self, msg):
        print(f"[WARNING] {msg}", file=sys.stderr)
        self.warnings.append(msg)

    def info(self, msg):
        print(f"[INFO] {msg}")

    def finish(self, fatal=None):
        fatal = self.strict if fatal is None else fatal
        if self.errors and fatal:
            print(
                f"[ERROR] {len(self.errors)} symmetry error(s), see above.",
                file=sys.stderr,
            )
            sys.exit(1)

    # --- units / geometry ------------------------------------------------- #
    def um(self, value) -> int:
        return int((Decimal(str(value)) * self.dbu).to_integral_value())

    def fmt(self, rect) -> str:
        return "(" + ", ".join(f"{v / self.dbu:.3f}" for v in rect) + ")"

    def rot(self, rect):
        return dr.rotate_rect(rect, self.cx2, self.cy2)

    # --- tech ------------------------------------------------------------- #
    def layer(self, name):
        layer = self.tech.findLayer(name)
        if layer is None:
            raise RuntimeError(f"Unknown layer '{name}'")
        return layer

    def width(self, name) -> int:
        return self.layer(name).getWidth()

    def spacing(self, name) -> int:
        return self.layer(name).getSpacing()

    def via(self, name):
        via = self.tech.findVia(name)
        if via is None:
            via = self.block.findVia(name)
        if via is None:
            raise RuntimeError(f"Unknown via '{name}'")
        return via

    def via_layers(self, name):
        via = self.via(name)
        return (via.getBottomLayer().getName(), via.getTopLayer().getName())

    def via_boxes(self, name):
        if name not in self._via_cache:
            boxes = []
            for b in self.via(name).getBoxes():
                boxes.append((b.getTechLayer().getName(), _box(b)))
            self._via_cache[name] = boxes
        return self._via_cache[name]

    # --- design ----------------------------------------------------------- #
    def inst(self, name):
        inst = self.block.findInst(self.reader.escape_verilog_name(name))
        if inst is None:
            inst = self.block.findInst(name)
        if inst is None:
            raise RuntimeError(
                f"Instance '{name}' not found (use the Verilog instance name)"
            )
        return inst

    def rows(self):
        out = []
        for row in self.block.getRows():
            out.append((row, _box(row.getBBox()), row.getOrient()))
        return out

    def row_at(self, y):
        for row, bbox, orient in self.rows():
            if bbox[1] == y:
                return row, bbox, orient
        return None

    def routes(self):
        fd, path = tempfile.mkstemp(suffix=".def")
        os.close(fd)
        try:
            self.reader.design.writeDef(path)
            with open(path, encoding="utf8") as f:
                text = f.read()
        finally:
            os.unlink(path)
        return dr.parse_net_routes(text, self.via_layers)

    def net(self, name):
        net = self.block.findNet(name)
        if net is None:
            for candidate in self.block.getNets():
                if _norm(candidate.getName()) == _norm(name):
                    return candidate
            raise RuntimeError(f"Net '{name}' not found")
        return net

    def special_rects(self):
        rects = []
        for net in self.block.getNets():
            for swire in net.getSWires():
                for sbox in swire.getWires():
                    if sbox.isVia():
                        try:
                            for shape in sbox.getViaBoxes():
                                rects.append(
                                    (shape.getTechLayer().getName(), _box(shape.getBox()))
                                )
                        except Exception:  # fall back to the via bbox
                            rects.append(("<via>", _box(sbox)))
                    else:
                        rects.append((sbox.getTechLayer().getName(), _box(sbox)))
        return rects

    def obstruction_rects(self):
        out = []
        for obs in self.block.getObstructions():
            b = obs.getBBox()
            out.append((b.getTechLayer().getName(), _box(b), obs))
        return out


# --------------------------------------------------------------------------- #
# Pairing
# --------------------------------------------------------------------------- #
def instance_pairs(ctx):
    pairs = []
    for entry in ctx.cfg.get("SYM_INSTANCES") or []:
        tok = entry.split()
        if len(tok) not in (4, 5):
            raise RuntimeError(f"Bad SYM_INSTANCES entry '{entry}'")
        pairs.append(tok)
    return pairs


def port_pairs(ctx):
    pairs = []
    for entry in ctx.cfg.get("SYM_PORTS") or []:
        tok = entry.split()
        if len(tok) != 4:
            raise RuntimeError(f"Bad SYM_PORTS entry '{entry}'")
        pairs.append(tok)
    return pairs


def _term_net(ctx, key):
    if key[0] == "I":
        iterm = ctx.inst(key[1]).findITerm(key[2])
        return None if iterm is None else iterm.getNet()
    bterm = ctx.block.findBTerm(key[1])
    return None if bterm is None else bterm.getNet()


def _net_terms(net):
    terms = set()
    for it in net.getITerms():
        terms.add(("I", it.getInst().getName(), it.getMTerm().getName()))
    for bt in net.getBTerms():
        terms.add(("B", bt.getName()))
    return terms


def derive_net_pairs(ctx):
    """Returns ({net: partner}, [unpaired signal nets])."""
    term_map = {}
    for tok in instance_pairs(ctx):
        rep, par = ctx.inst(tok[0]), ctx.inst(tok[1])
        for it in rep.getITerms():
            m = it.getMTerm().getName()
            a = ("I", rep.getName(), m)
            b = ("I", par.getName(), m)
            term_map[a] = b
            term_map[b] = a
    for tok in port_pairs(ctx):
        a, b = ("B", tok[0]), ("B", tok[1])
        term_map[a] = b
        term_map[b] = a

    pairs = {}
    unpaired = []
    for net in ctx.block.getNets():
        if net.getSigType() in SUPPLY:
            continue
        terms = _net_terms(net)
        if len(terms) < 2:
            continue
        mapped = [term_map.get(t) for t in terms]
        if all(m is None for m in mapped):
            unpaired.append(net.getName())
            continue
        if any(m is None for m in mapped):
            missing = sorted(str(t) for t, m in zip(terms, mapped) if m is None)
            ctx.err(
                f"Net '{net.getName()}' is only partially covered by symmetric pairs: {missing}"
            )
            continue
        partner = _term_net(ctx, mapped[0])
        if partner is None:
            ctx.err(f"Partner terminal {mapped[0]} of net '{net.getName()}' is unconnected")
            continue
        if partner.getName() == net.getName():
            ctx.err(
                f"Net '{net.getName()}' maps onto itself under the rotation. A single net "
                + "cannot be point-symmetric unless it passes through the center; split it "
                + "into two ports (like nl_en_a/nl_en_b) instead."
            )
            continue
        if _net_terms(partner) != set(mapped):
            ctx.err(
                f"Net '{net.getName()}' and its partner '{partner.getName()}' do not have "
                + "corresponding terminals"
            )
            continue
        pairs[net.getName()] = partner.getName()
    return pairs, sorted(unpaired)


# --------------------------------------------------------------------------- #
# place
# --------------------------------------------------------------------------- #
def _place_instances(ctx):
    for tok in instance_pairs(ctx):
        rep_name, par_name, x, y = tok[:4]
        rep, par = ctx.inst(rep_name), ctx.inst(par_name)
        master = rep.getMaster()
        if master.getName() != par.getMaster().getName():
            ctx.err(f"{rep_name} and {par_name} use different cells")
            continue
        w, h = master.getWidth(), master.getHeight()
        x, y = ctx.um(x), ctx.um(y)
        found = ctx.row_at(y)
        if found is None:
            ctx.err(f"{rep_name}: y = {y / ctx.dbu} um is not the bottom of a row")
            continue
        row, rbox, rorient = found
        if len(tok) == 5 and tok[4].upper() == "FLIPX":
            orient = FLIPX[rorient]  # x-mirrored relative to the row
        else:
            orient = LEF2OA.get(tok[4], tok[4]) if len(tok) == 5 else rorient
        if orient not in ROW_ALLOWED.get(rorient, {rorient}):
            ctx.err(f"{rep_name}: orientation {orient} not legal in a {rorient} row")
        site_w = row.getSite().getWidth()
        if (x - rbox[0]) % site_w != 0:
            ctx.err(f"{rep_name}: x = {x / ctx.dbu} um is not on the site grid")
        px, py = ctx.cx2 - x - w, ctx.cy2 - y - h
        porient = ROT180[orient]
        pfound = ctx.row_at(py)
        if pfound is None:
            ctx.err(f"{par_name}: rotated y = {py / ctx.dbu} um is not the bottom of a row")
            continue
        prow, pbox, prorient = pfound
        if porient not in ROW_ALLOWED.get(prorient, {prorient}):
            ctx.err(
                f"{par_name}: rotated orientation {porient} not legal in a {prorient} row "
                + "(use an even number of rows, symmetric about the die center)"
            )
        if (px - pbox[0]) % site_w != 0:
            ctx.err(f"{par_name}: rotated x = {px / ctx.dbu} um is not on the site grid")
        for inst, ix, iy, io in ((rep, x, y, orient), (par, px, py, porient)):
            inst.setOrient(io)
            inst.setLocation(ix, iy)
            inst.setPlacementStatus("FIRM")
            ctx.info(f"Placed {inst.getName()} at ({ix / ctx.dbu}, {iy / ctx.dbu}) {io}")


def _place_taps(ctx):
    tap_name = ctx.cfg.get("WELLTAP_CELL")
    end_name = ctx.cfg.get("ENDCAP_CELL")
    if not tap_name:
        return
    master = ctx.db.findMaster(tap_name)
    if master is None:
        ctx.warn(f"Well tap cell {tap_name} not found, not re-placing taps")
        return
    old = [i for i in ctx.block.getInsts() if i.getMaster().getName() == tap_name]
    for inst in old:
        _static("dbInst", "destroy")(inst)
    ends = [i for i in ctx.block.getInsts() if i.getMaster().getName() == end_name]
    vdd = ctx.block.findNet((ctx.cfg.get("VDD_NETS") or ["VDD"])[0])
    gnd = ctx.block.findNet((ctx.cfg.get("GND_NETS") or ["VSS"])[0])
    tap_w = master.getWidth()
    end_w = max([i.getMaster().getWidth() for i in ends], default=0)
    count = 0
    longest = 0
    for idx, (row, rbox, rorient) in enumerate(sorted(ctx.rows(), key=lambda r: r[1][1])):
        longest = max(longest, rbox[2] - rbox[0])
        row_ends = [_box(i.getBBox()) for i in ends if i.getBBox().yMin() == rbox[1]]
        left = max([b[2] for b in row_ends if b[0] == rbox[0]], default=rbox[0])
        right = min([b[0] for b in row_ends if b[2] == rbox[2]], default=rbox[2])
        for side, x, orient in (
            ("l", left, rorient),
            ("r", right - tap_w, FLIPX[rorient]),
        ):
            inst = _static("dbInst", "create")(ctx.block, master, f"sym_tap_{idx}_{side}")
            inst.setOrient(orient)
            inst.setLocation(x, rbox[1])
            inst.setPlacementStatus("FIRM")
            for it in inst.getITerms():
                st = it.getMTerm().getSigType()
                if st == "POWER" and vdd is not None:
                    it.connect(vdd)
                elif st == "GROUND" and gnd is not None:
                    it.connect(gnd)
            count += 1
    # The standard tap insertion puts taps FP_TAPCELL_DIST apart in a
    # checkerboard, i.e. 2 * FP_TAPCELL_DIST apart within one row; taps at
    # both ends of every row are at least as dense as long as the rows are
    # not longer than that.
    dist = ctx.cfg.get("FP_TAPCELL_DIST")
    if dist is not None and longest - 2 * end_w - tap_w > 2 * ctx.um(dist):
        ctx.warn(
            "Rows are longer than FP_TAPCELL_DIST; the symmetric taps only sit at the "
            + "row ends, check latch-up spacing"
        )
    ctx.info(f"Replaced {len(old)} well tap(s) by {count} symmetric ones")


def _symmetrize_orientations(ctx, master_names):
    """Fixes orientations of physical-only cells whose rotated twin exists."""
    insts = [i for i in ctx.block.getInsts() if i.getMaster().getName() in master_names]
    by_box = {(i.getMaster().getName(), _box(i.getBBox())): i for i in insts}
    for inst in insts:
        b = _box(inst.getBBox())
        # doubled center; only fix twins starting from the lower (or lower-left) half
        if (b[1] + b[3], b[0] + b[2]) >= (ctx.cy2, ctx.cx2):
            continue
        twin = by_box.get((inst.getMaster().getName(), ctx.rot(b)))
        if twin is None or twin.getName() == inst.getName():
            continue
        want = ROT180[inst.getOrient()]
        if twin.getOrient() != want:
            loc = _box(twin.getBBox())
            twin.setOrient(want)
            twin.setLocation(loc[0], loc[1])
            ctx.info(f"Re-oriented {twin.getName()} to {want}")


def _place_ports(ctx):
    for rep, par, edge, pos in port_pairs(ctx):
        edge = edge.upper()
        pos = ctx.um(pos)
        if edge in ("N", "S"):
            layer = ctx.layer(ctx.cfg["IO_PIN_V_LAYER"])
            mult = Decimal(str(ctx.cfg.get("IO_PIN_V_THICKNESS_MULT", 2)))
            length_cfg = ctx.cfg.get("IO_PIN_V_LENGTH")
        elif edge in ("E", "W"):
            layer = ctx.layer(ctx.cfg["IO_PIN_H_LAYER"])
            mult = Decimal(str(ctx.cfg.get("IO_PIN_H_THICKNESS_MULT", 2)))
            length_cfg = ctx.cfg.get("IO_PIN_H_LENGTH")
        else:
            ctx.err(f"Bad edge '{edge}' for port {rep}")
            continue
        width = int(mult * layer.getWidth())
        if length_cfg is not None:
            length = ctx.um(length_cfg)
        else:
            # minimum-area rule; depending on the OpenROAD version getArea()
            # returns um^2 or DBU^2 (min-area rules are far below 100 um^2 and
            # far above 100 DBU^2)
            area = layer.getArea()
            area_dbu2 = area * ctx.dbu * ctx.dbu if area < 100 else area
            length = max(int(math.ceil(area_dbu2 / width)), width)
        x0, y0, x1, y1 = ctx.die
        if length > min(x1 - x0, y1 - y0) // 4:
            ctx.err(f"Port {rep}: pin length {length / ctx.dbu} um is implausible, set IO_PIN_V_LENGTH / IO_PIN_H_LENGTH")
            continue
        lo = pos - width // 2
        if edge == "S":
            rect = (lo, y0, lo + width, y0 + length)
        elif edge == "N":
            rect = (lo, y1 - length, lo + width, y1)
        elif edge == "W":
            rect = (x0, lo, x0 + length, lo + width)
        else:
            rect = (x1 - length, lo, x1, lo + width)
        _check_on_track(ctx, layer, pos, edge in ("N", "S"), f"port {rep}")
        for name, r in ((rep, rect), (par, ctx.rot(rect))):
            bterm = ctx.block.findBTerm(name)
            if bterm is None:
                ctx.err(f"Port '{name}' not found")
                continue
            for bpin in list(bterm.getBPins()):
                _static("dbBPin", "destroy")(bpin)
            bpin = _static("dbBPin", "create")(bterm)
            bpin.setPlacementStatus("FIRM")
            _static("dbBox", "create")(bpin, layer, *r)
            ctx.info(f"Placed port {name} on {layer.getName()} at {ctx.fmt(r)}")


def _check_on_track(ctx, layer, pos, vertical, what):
    grid = ctx.block.findTrackGrid(layer)
    if grid is None:
        return
    try:
        origin, count, step = grid.getGridPatternX(0) if vertical else grid.getGridPatternY(0)
    except Exception:
        return
    if (pos - origin) % step != 0:
        ctx.warn(f"{what} at {pos / ctx.dbu} um is not on a {layer.getName()} track")


def keepout_rects(ctx):
    k = ctx.um(ctx.cfg.get("SYM_KEEPOUT") or 0)
    if k <= 0:
        return []
    if ctx.cx2 % 2 or ctx.cy2 % 2:
        raise RuntimeError("Die center is not on the DBU grid")
    cx, cy = ctx.cx2 // 2, ctx.cy2 // 2
    return [
        (name, (cx - k, cy - k, cx + k, cy + k))
        for name in (ctx.cfg.get("SYM_KEEPOUT_LAYERS") or [])
    ]


def _signal_layers(ctx):
    """The signal routing layers RT_MIN_LAYER .. RT_MAX_LAYER."""
    routing = [l for l in ctx.tech.getLayers() if l.getType() == "ROUTING"]
    names = [l.getName() for l in routing]
    lo_name, hi_name = ctx.cfg.get("RT_MIN_LAYER"), ctx.cfg.get("RT_MAX_LAYER")
    lo = names.index(lo_name) if lo_name in names else 0
    hi = names.index(hi_name) if hi_name in names else len(names) - 1
    return routing[lo : hi + 1]


def _check_environment(ctx):
    # instances
    keys = set()
    insts = list(ctx.block.getInsts())
    for inst in insts:
        keys.add((inst.getMaster().getName(), _box(inst.getBBox()), inst.getOrient()))
    for inst in insts:
        b = _box(inst.getBBox())
        want = (inst.getMaster().getName(), ctx.rot(b), ROT180.get(inst.getOrient()))
        if want not in keys:
            ctx.err(
                f"Instance {inst.getName()} ({want[0]}) at {ctx.fmt(b)} has no rotated twin"
            )
    # overlaps
    boxes = sorted((_box(i.getBBox()), i.getName()) for i in insts)
    for a in range(len(boxes)):
        for b in range(a + 1, len(boxes)):
            ra, rb = boxes[a][0], boxes[b][0]
            if rb[0] >= ra[2]:
                break
            if ra[0] < rb[2] and rb[0] < ra[2] and ra[1] < rb[3] and rb[1] < ra[3]:
                ctx.err(f"Instances {boxes[a][1]} and {boxes[b][1]} overlap")
    # rows
    rows = {(bbox, orient) for _, bbox, orient in ctx.rows()}
    for bbox, orient in rows:
        twin_orient = {"R0": "MX", "MX": "R0"}.get(orient, orient)
        if (ctx.rot(bbox), twin_orient) not in rows:
            ctx.err(f"Row at {ctx.fmt(bbox)} ({orient}) has no rotated twin")
    # tracks (only the signal routing layers RT_MIN_LAYER .. RT_MAX_LAYER have
    # to be symmetric; e.g. GF180 Metal5 has a 0.9 um pitch that no die with
    # Metal1-4 symmetric tracks can match, and nothing is routed there)
    for layer in _signal_layers(ctx):
        grid = ctx.block.findTrackGrid(layer)
        if grid is None:
            continue
        for axis, n_fn, p_fn, c2 in (
            ("x", grid.getNumGridPatternsX, grid.getGridPatternX, ctx.cx2),
            ("y", grid.getNumGridPatternsY, grid.getGridPatternY, ctx.cy2),
        ):
            for i in range(n_fn()):
                origin, count, step = p_fn(i)
                if 2 * origin + (count - 1) * step != c2:
                    ctx.err(
                        f"{layer.getName()} {axis}-tracks (origin {origin / ctx.dbu}, "
                        + f"{count} x {step / ctx.dbu}) are not symmetric about the die center"
                    )
    # PDN and other special wiring
    special = set(ctx.special_rects())
    bad = [r for r in special if (r[0], ctx.rot(r[1])) not in special]
    for layer, r in sorted(bad)[:20]:
        ctx.err(f"Special wiring on {layer} at {ctx.fmt(r)} has no rotated twin")
    if len(bad) > 20:
        ctx.err(f"... and {len(bad) - 20} more asymmetric special shapes")
    # obstructions
    obs = {(layer, r) for layer, r, _ in ctx.obstruction_rects()}
    for layer, r in sorted(obs):
        if (layer, ctx.rot(r)) not in obs:
            ctx.err(f"Obstruction on {layer} at {ctx.fmt(r)} has no rotated twin")
    # ports
    paired = set()
    for rep, par, _, _ in port_pairs(ctx):
        paired.update((rep, par))
        a, b = ctx.block.findBTerm(rep), ctx.block.findBTerm(par)
        if a is None or b is None:
            continue
        ra = sorted(
            (bx.getTechLayer().getName(), ctx.rot(_box(bx)))
            for bp in a.getBPins()
            for bx in bp.getBoxes()
        )
        rb = sorted(
            (bx.getTechLayer().getName(), _box(bx))
            for bp in b.getBPins()
            for bx in bp.getBoxes()
        )
        if ra != rb:
            ctx.err(f"Ports {rep} and {par} are not rotated copies of each other")
    for bterm in ctx.block.getBTerms():
        if bterm.getSigType() not in SUPPLY and bterm.getName() not in paired:
            ctx.warn(f"Port {bterm.getName()} is not part of a symmetric port pair")


@click.command()
@click_odb
def place(reader):
    ctx = Ctx(reader)
    ctx.info(f"Symmetry center: ({ctx.cx2 / 2 / ctx.dbu}, {ctx.cy2 / 2 / ctx.dbu}) um")
    _place_instances(ctx)
    _place_taps(ctx)
    names = {ctx.cfg.get("ENDCAP_CELL"), ctx.cfg.get("WELLTAP_CELL")} - {None}
    _symmetrize_orientations(ctx, names)
    _place_ports(ctx)
    for name, r in keepout_rects(ctx):
        _static("dbObstruction", "create")(ctx.block, ctx.layer(name), *r)
        ctx.info(f"Center keep-out on {name} at {ctx.fmt(r)}")
    _check_environment(ctx)
    ctx.finish()


# --------------------------------------------------------------------------- #
# plan / hide / mirror / verify
# --------------------------------------------------------------------------- #
@click.command()
@click.option("--out", "out_path", required=True)
@click_odb
def plan(reader, out_path):
    ctx = Ctx(reader)
    pairs, unpaired = derive_net_pairs(ctx)
    ctx.finish(fatal=True)
    stages = []
    used = set()
    for ref in ctx.cfg.get("SYM_ROUTE_ORDER") or []:
        inst_name, _, pin = ref.rpartition("/")
        iterm = ctx.inst(inst_name).findITerm(pin)
        net = None if iterm is None else iterm.getNet()
        if net is None or net.getName() not in pairs:
            raise RuntimeError(f"SYM_ROUTE_ORDER entry '{ref}' is not on a paired net")
        rep = net.getName()
        if rep in used:
            continue
        stages.append({"rep": rep, "partner": pairs[rep]})
        used.update((rep, pairs[rep]))
    for rep in sorted(pairs):
        if rep not in used:
            stages.append({"rep": rep, "partner": pairs[rep]})
            used.update((rep, pairs[rep]))
    for net in unpaired:
        ctx.warn(f"Net {net} is not part of a symmetric pair and is routed normally")
    for s in stages:
        ctx.info(f"Stage: route {s['rep']}, rotate onto {s['partner']}")
    with open(out_path, "w") as f:
        json.dump({"stages": stages, "unpaired": unpaired}, f, indent=2)


@click.command()
@click.option("--rep", required=True)
@click.option("--out", "out_path", required=True)
@click_odb
def hide(reader, rep, out_path):
    ctx = Ctx(reader)
    rep_net = ctx.net(rep)
    if rep_net.getWire() is not None:
        _static("dbWire", "destroy")(rep_net.getWire())
    hidden = []
    for net in ctx.block.getNets():
        if net.getSigType() in SUPPLY or net.isSpecial():
            continue
        if net.getName() == rep_net.getName():
            continue
        if net.getWire() is not None:
            continue  # already frozen
        if len(_net_terms(net)) < 2:
            continue
        net.setSpecial()
        hidden.append(net.getName())
    ctx.info(f"Routing only {rep}; temporarily hidden: {', '.join(hidden) or '-'}")
    with open(out_path, "w") as f:
        json.dump({"rep": rep, "hidden": hidden}, f, indent=2)


def _encode(ctx, net, elements, wire_type="FIXED"):
    wire = net.getWire()
    if wire is not None:
        _static("dbWire", "destroy")(wire)
    wire = _static("dbWire", "create")(net)
    enc = odb.dbWireEncoder()
    enc.begin(wire)

    def point(x, y, ext):
        if ext is None:
            enc.addPoint(x, y)
        else:
            enc.addPoint(x, y, ext, 0)

    for e in elements:
        enc.newPath(ctx.layer(e.layer), wire_type)
        if isinstance(e, dr.Seg):
            point(e.x1, e.y1, e.e1)
            point(e.x2, e.y2, e.e2)
        elif isinstance(e, dr.Via):
            enc.addPoint(e.x, e.y)
            tech_via = ctx.tech.findVia(e.name)
            if tech_via is not None:
                enc.addTechVia(tech_via)
            else:
                enc.addVia(ctx.block.findVia(e.name))
        elif isinstance(e, dr.Patch):
            enc.addPoint(e.x, e.y)
            enc.addRect(e.dx1, e.dy1, e.dx2, e.dy2)
    enc.end()
    net.setWireType(wire_type)


def _all_other_rects(ctx, routes, exclude):
    rects = []
    for name, elements in routes.items():
        if _norm(name) in exclude:
            continue
        rects.extend(dr.rects_of(elements, ctx.width, ctx.via_boxes))
    rects.extend(r for r in ctx.special_rects() if r[0] != "<via>")
    return rects


def _obstruct_layers(ctx, layer_name):
    layer = ctx.layer(layer_name)
    if layer.getType() == "ROUTING":
        return [layer]
    out = [layer.getLowerLayer(), layer.getUpperLayer()]
    return [lay for lay in out if lay is not None]


@click.command()
@click.option("--rep", required=True)
@click.option("--partner", required=True)
@click.option("--hidden", "hidden_path", required=True)
@click.option("--obs-log", "obs_log", required=True)
@click.option("--out", "out_path", required=True)
@click_odb
def mirror(reader, rep, partner, hidden_path, obs_log, out_path):
    ctx = Ctx(reader)
    with open(hidden_path) as f:
        for name in json.load(f)["hidden"]:
            ctx.net(name).clearSpecial()
    rep_net, par_net = ctx.net(rep), ctx.net(partner)
    routes = ctx.routes()
    rep_el = routes.get(_norm(rep_net.getName()))
    if not rep_el:
        raise RuntimeError(f"Net {rep} has no routing after detailed routing")
    for name in sorted({e.name for e in rep_el if isinstance(e, dr.Via)}):
        if not dr.via_is_point_symmetric(ctx.via_boxes(name)):
            raise RuntimeError(
                f"Via {name} used by {rep} is not point-symmetric; it cannot be rotated"
            )
    rot_el = dr.rotate_all(rep_el, ctx.cx2, ctx.cy2)
    rep_rects = dr.rects_of(rep_el, ctx.width, ctx.via_boxes)
    rot_rects = dr.rects_of(rot_el, ctx.width, ctx.via_boxes)
    exclude = {_norm(rep_net.getName()), _norm(par_net.getName())}
    conflicts = dr.find_conflicts(rep_rects, rot_rects, ctx.spacing)
    conflicts += dr.find_conflicts(
        rot_rects, _all_other_rects(ctx, routes, exclude), ctx.spacing
    )
    result = {"rep": rep, "partner": partner}
    if conflicts:
        log = []
        if os.path.exists(obs_log):
            with open(obs_log) as f:
                log = json.load(f)
        for layer_name, a, b in conflicts:
            box = (min(a[0], b[0]), min(a[1], b[1]), max(a[2], b[2]), max(a[3], b[3]))
            for layer in _obstruct_layers(ctx, layer_name):
                for r in (box, ctx.rot(box)):
                    entry = [layer.getName(), list(r)]
                    if entry in log:
                        continue
                    _static("dbObstruction", "create")(ctx.block, layer, *r)
                    log.append(entry)
            ctx.warn(
                f"{rep} clashes with its rotated copy on {layer_name} at {ctx.fmt(box)}; "
                + "adding a symmetric obstruction pair and re-routing"
            )
        with open(obs_log, "w") as f:
            json.dump(log, f)
        _static("dbWire", "destroy")(rep_net.getWire())
        result["status"] = "retry"
        result["conflicts"] = [[c[0], list(c[1]), list(c[2])] for c in conflicts]
    else:
        _encode(ctx, rep_net, rep_el)
        _encode(ctx, par_net, rot_el)
        ctx.info(
            f"Froze {rep} and its rotated copy {partner} as FIXED wiring "
            + f"({len(rep_el)} elements)"
        )
        result["status"] = "ok"
    with open(out_path, "w") as f:
        json.dump(result, f, indent=2)


@click.command()
@click.option("--obs-log", "obs_log", required=True)
@click.option("--out", "out_path", required=True)
@click_odb
def verify(reader, obs_log, out_path):
    ctx = Ctx(reader)
    # 1. remove helper obstructions
    remove = [[name, list(r)] for name, r in keepout_rects(ctx)]
    if os.path.exists(obs_log):
        with open(obs_log) as f:
            remove += json.load(f)
    for layer, r, obs in ctx.obstruction_rects():
        if [layer, list(r)] in remove:
            _static("dbObstruction", "destroy")(obs)
    # 2. environment
    _check_environment(ctx)
    # 3. nets
    pairs, unpaired = derive_net_pairs(ctx)
    routes = ctx.routes()
    report = {"pairs": [], "unpaired": unpaired}
    done = set()
    for rep, par in sorted(pairs.items()):
        if rep in done:
            continue
        done.update((rep, par))
        ra = dr.rects_of(routes.get(_norm(rep), []), ctx.width, ctx.via_boxes)
        rb = dr.rects_of(routes.get(_norm(par), []), ctx.width, ctx.via_boxes)
        ok = bool(ra) and dr.same_geometry([(lay, ctx.rot(r)) for lay, r in ra], rb)
        report["pairs"].append({"net": rep, "partner": par, "symmetric": ok})
        if ok:
            ctx.info(f"{rep} <-> {par}: exact 180 degree copies ({len(ra)} shapes)")
        else:
            ctx.err(f"{rep} <-> {par}: routing is NOT point-symmetric")
    # 4. net-to-net spacing on the signal routing layers. The detailed router
    #    does not reliably keep its distance to FIXED wiring (it can report 0
    #    violations for a wire placed right on top of a frozen net), so every
    #    pair of routed nets is checked here independently of the router.
    layers = {l.getName() for l in _signal_layers(ctx)}
    shapes = {
        name: [(lay, r) for lay, r in dr.rects_of(el, ctx.width, ctx.via_boxes) if lay in layers]
        for name, el in routes.items()
    }
    names = sorted(shapes)
    shorts = 0
    for i, a in enumerate(names):
        for b in names[i + 1 :]:
            for layer, ra, rb in dr.find_conflicts(shapes[a], shapes[b], ctx.spacing):
                shorts += 1
                if shorts <= 20:
                    ctx.err(
                        f"Nets {a} and {b} violate the {layer} spacing at "
                        + f"{ctx.fmt(ra)} / {ctx.fmt(rb)}"
                    )
    if shorts > 20:
        ctx.err(f"... and {shorts - 20} more net-to-net spacing violations")
    report["spacing_violations"] = shorts
    # 5. release the frozen wiring: FIXED only had to protect the finished pairs
    #    from the detailed router of the later stages. OpenROAD treats a design
    #    without any ROUTED net as unrouted (check_antennas: ANT-0008), so the
    #    nets are handed on as ROUTED (no router runs after Sym.Routing).
    released = []
    for net in ctx.block.getNets():
        if net.getSigType() in SUPPLY or net.isSpecial() or net.getWire() is None:
            continue
        if net.getWireType() == "FIXED":
            net.setWireType("ROUTED")
            released.append(net.getName())
    ctx.info(f"Released {len(released)} frozen net(s) as ROUTED")
    report["released"] = sorted(released)
    report["errors"] = ctx.errors
    report["warnings"] = ctx.warnings
    with open(out_path, "w") as f:
        json.dump(report, f, indent=2)
    ctx.finish()


@click.group
def cli():
    pass


for command in (place, plan, hide, mirror, verify):
    cli.add_command(command)

if __name__ == "__main__":
    cli()
