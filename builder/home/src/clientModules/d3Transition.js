// Mermaid's tooltip code calls selection.transition(), which only exists on
// d3-selection's prototype after d3-transition has been imported somewhere in
// the same bundle. Import it once, before any diagram renders.
import 'd3-transition';
