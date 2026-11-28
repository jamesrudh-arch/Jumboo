/* A do-nothing stand-in for a shared library that background-mode Blender links
 * against but never calls.
 *
 * Blender's binary lists libXrender, libGL, libcuda and friends as NEEDED even
 * when it is only ever run as `blender -b`. Those symbols are bound lazily, so a
 * library that resolves nothing still loads — and the first real call would
 * crash, which is exactly what we want if the assumption is ever wrong: a loud
 * failure, not a silently wrong render.
 */
void leverage_stub_anchor(void) {}
