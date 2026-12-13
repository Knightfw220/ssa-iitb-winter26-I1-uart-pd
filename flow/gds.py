# SPDX-License-Identifier: Apache-2.0
# Run inside KLayout: merge the routed DEF with the cell GDS using the
# merge function from OpenROAD-flow-scripts (util/def2stream.py).
import sys
import pya

sys.path.insert(0, orfs_util)
from def2stream import merge_gds

errors = merge_gds(pya, tech, "", in_def, top, cell_gds, "", out_gds)
sys.exit(1 if errors else 0)
