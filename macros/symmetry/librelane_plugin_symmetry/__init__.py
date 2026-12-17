"""
LibreLane plugin: point-symmetric (180 degree rotation) placement and routing
for small hard macros such as cross-coupled PUF cells.

Make the directory *containing* this package importable (e.g. via PYTHONPATH);
LibreLane then auto-loads it because the package name starts with
``librelane_plugin_``. It registers:

* ``Sym.Placement`` - see ``sym_odb.py place``
* ``Sym.Routing``   - staged routing: for every net pair, hide all other
                      unrouted nets, run OpenROAD.GlobalRouting and
                      OpenROAD.DetailedRouting for the representative only,
                      rotate it onto its partner and freeze both as FIXED;
                      the final verify stage releases them as ROUTED.
* ``SymmetricClassic`` - the Classic flow with Sym.Placement inserted before
                      detailed placement (which then only checks it) and
                      the routing block (GRT, antenna and resizer repairs,
                      DRT) replaced by Sym.Routing.
"""

import json
import os
from decimal import Decimal
from typing import List, Optional, Tuple

from librelane.config import Variable
from librelane.flows import Flow
from librelane.flows.classic import Classic
from librelane.logging import info, warn
from librelane.state import DesignFormat, State
try:  # LibreLane >= 3.1: librelane.steps.common
    from librelane.steps.common import io_layer_variables
except ImportError:  # LibreLane 3.0.x
    from librelane.steps.common_variables import io_layer_variables
from librelane.steps.odb import OdbpyStep
from librelane.steps.openroad import DetailedRouting, GlobalRouting, TapEndcapInsertion
from librelane.steps.step import MetricsUpdate, Step, StepError, ViewsUpdate

SCRIPT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "sym_odb.py")

sym_variables = [
    Variable(
        "SYM_INSTANCES",
        List[str],
        "Instance pairs as 'REP PARTNER X Y [ORIENT]'. REP is placed with its "
        + "lower-left corner at (X, Y) in um (orientation defaults to the row's; "
        + "FLIPX = mirrored in x relative to the row, or an explicit N/FN/S/FS); "
        + "PARTNER is placed at the 180 degree rotation around the die center.",
    ),
    Variable(
        "SYM_PORTS",
        Optional[List[str]],
        "Port pairs as 'REP PARTNER EDGE POS': REP is placed on EDGE (N/S/E/W) "
        + "centered at POS um along that edge, PARTNER at the rotated position.",
        default=None,
    ),
    Variable(
        "SYM_ROUTE_ORDER",
        Optional[List[str]],
        "Routing order of the net pairs, given as 'INSTANCE/PIN' references to "
        + "the representative net. Pairs not listed are routed afterwards.",
        default=None,
    ),
    Variable(
        "SYM_KEEPOUT",
        Decimal,
        "Half size of a square routing keep-out around the symmetry center. It "
        + "keeps a net and its rotated copy from meeting at the center.",
        default=Decimal("0.56"),
        units="µm",
    ),
    Variable(
        "SYM_KEEPOUT_LAYERS",
        List[str],
        "Layers that receive the center keep-out.",
        default=["Metal2", "Metal3"],
    ),
    Variable(
        "SYM_MAX_ATTEMPTS",
        int,
        "Routing attempts per net pair before giving up. After a clash between a "
        + "net and its rotated copy, a symmetric obstruction pair is added at "
        + "the clash and the net is re-routed.",
        default=4,
    ),
    Variable(
        "SYM_STRICT",
        bool,
        "Treat any detected asymmetry as an error.",
        default=True,
    ),
]


def _merge_vars(*lists) -> List[Variable]:
    seen = {}
    for lst in lists:
        for var in lst:
            seen.setdefault(var.name, var)
    return list(seen.values())


class _SymOdb(OdbpyStep):
    """Runs one sub-command of sym_odb.py (internal helper of Sym.Routing)."""

    id = "Sym.Odb"
    name = "Symmetry helper"
    config_vars = _merge_vars(
        OdbpyStep.config_vars,
        io_layer_variables,
        [v for v in TapEndcapInsertion.config_vars if v.name == "FP_TAPCELL_DIST"],
        sym_variables,
    )
    sym_args: List[str] = []

    def get_script_path(self) -> str:
        return SCRIPT

    def get_subcommand(self) -> List[str]:
        return self.sym_args[:1]

    def get_command(self) -> List[str]:
        assert self.config_path is not None
        return (
            super().get_command()
            + ["--step-config", self.config_path]
            + self.sym_args[1:]
        )


@Step.factory.register()
class SymmetricPlacement(_SymOdb):
    """
    Places SYM_INSTANCES and SYM_PORTS point-symmetrically around the die
    center, re-places well taps in symmetric pairs, adds the center keep-out
    and checks that rows, tracks, PDN and all instances are point-symmetric.
    """

    id = "Sym.Placement"
    name = "Point-Symmetric Placement"
    sym_args = ["place"]


@Step.factory.register()
class SymmetricRouting(Step):
    """
    Routes every net pair so that the partner is the exact 180 degree rotated
    copy of its representative (see module docstring).
    """

    id = "Sym.Routing"
    name = "Point-Symmetric Routing"

    inputs = [DesignFormat.ODB]
    outputs = list(
        dict.fromkeys(GlobalRouting.outputs + DetailedRouting.outputs + _SymOdb.outputs)
    )
    config_vars = _merge_vars(
        GlobalRouting.config_vars, DetailedRouting.config_vars, _SymOdb.config_vars
    )

    def run(self, state_in: State, **kwargs) -> Tuple[ViewsUpdate, MetricsUpdate]:
        state = state_in
        counter = [0]
        obs_log = os.path.join(self.step_dir, "sym_obstructions.json")

        def sub(step_cls, label: str, args: Optional[List[str]] = None) -> State:
            nonlocal state
            counter[0] += 1
            step = step_cls(self.config, state)
            if args is not None:
                step.sym_args = args
            step_dir = os.path.join(self.step_dir, f"{counter[0]:02d}-{label}")
            state = step.start(toolbox=self.toolbox, step_dir=step_dir, _no_rule=True)
            return state

        def path(name: str) -> str:
            return os.path.join(self.step_dir, name)

        sub(_SymOdb, "plan", ["plan", "--out", path("plan.json")])
        with open(path("plan.json")) as f:
            plan = json.load(f)

        drc_errors = 0
        attempts = int(self.config["SYM_MAX_ATTEMPTS"])
        for i, stage in enumerate(plan["stages"]):
            rep, partner = stage["rep"], stage["partner"]
            for attempt in range(attempts):
                tag = f"s{i}a{attempt}"
                hidden = path(f"{tag}-hidden.json")
                result = path(f"{tag}-result.json")
                sub(_SymOdb, f"hide-{tag}", ["hide", "--rep", rep, "--out", hidden])
                sub(GlobalRouting, f"grt-{tag}")
                sub(DetailedRouting, f"drt-{tag}")
                drc_errors = max(drc_errors, int(state.metrics.get("route__drc_errors", 0)))
                sub(
                    _SymOdb,
                    f"mirror-{tag}",
                    [
                        "mirror",
                        "--rep",
                        rep,
                        "--partner",
                        partner,
                        "--hidden",
                        hidden,
                        "--obs-log",
                        obs_log,
                        "--out",
                        result,
                    ],
                )
                with open(result) as f:
                    status = json.load(f)["status"]
                if status == "ok":
                    info(f"[Sym] {rep} -> {partner}: symmetric after {attempt + 1} attempt(s)")
                    break
            else:
                raise StepError(
                    f"Could not route {rep} without clashing with its rotated copy "
                    + f"after {attempts} attempts. Move the cells further apart or "
                    + "change SYM_ROUTE_ORDER."
                )

        if plan["unpaired"]:
            warn(f"[Sym] Routing unpaired nets normally: {', '.join(plan['unpaired'])}")
            sub(GlobalRouting, "grt-unpaired")
            sub(DetailedRouting, "drt-unpaired")
            drc_errors = max(drc_errors, int(state.metrics.get("route__drc_errors", 0)))

        sub(
            _SymOdb,
            "verify",
            ["verify", "--obs-log", obs_log, "--out", path("symmetry_report.json")],
        )
        if drc_errors:
            warn(
                f"[Sym] The detailed router reported up to {drc_errors} DRC violation(s) "
                + "in one of the stages; check the drt reports in the stage directories."
            )

        views_updates: dict = {}
        metrics_updates: dict = {}
        for key in state:
            if state_in.get(key) != state.get(key) and DesignFormat.factory.get(
                key
            ) in self.outputs:
                views_updates[key] = state[key]
        for key in state.metrics:
            if state_in.metrics.get(key) != state.metrics.get(key):
                metrics_updates[key] = state.metrics[key]
        metrics_updates["sym__stage_drc_errors__max"] = drc_errors
        return views_updates, metrics_updates


_DROP = {
    "OpenROAD.GlobalRouting",
    "OpenROAD.CheckAntennas",  # the pre-DRT one; ids are normalized per flow
    "OpenROAD.RepairDesignPostGRT",
    "Odb.DiodesOnPorts",
    "Odb.HeuristicDiodeInsertion",
    "OpenROAD.RepairAntennas",
    "OpenROAD.ResizerTimingPostGRT",
    "OpenROAD.STAMidPNR-3",
}


def _symmetric_steps():
    steps = []
    for step in Classic.Steps:
        if step.id in _DROP:
            continue
        if step.id == "OpenROAD.DetailedRouting":
            steps.append(SymmetricRouting)
            continue
        if step.id == "OpenROAD.DetailedPlacement":
            # Sym.Placement places every cell FIRM, so the detailed placer
            # only checks the result: legalizing the global placement first
            # can fail in these nearly full macros (DPL-0036) and is not
            # needed, because Sym.Placement overrides it anyway.
            steps.append(SymmetricPlacement)
        steps.append(step)
    return steps


@Flow.factory.register()
class SymmetricClassic(Classic):
    """
    Classic flow with point-symmetric placement and routing (see
    librelane_plugin_symmetry). Intended for small, hand-placed macros only.
    """

    Steps = _symmetric_steps()
