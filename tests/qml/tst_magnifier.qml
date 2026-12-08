import QtQuick
import QtTest
import "../../qml"

// Lupa: two fingers tapped twice zoom in around them, again to zoom out;
// two fingers drag the view, never past the screen's edges.
TestCase {
    name: "Magnifier"
    width: 432; height: 960

    Magnifier { id: lens; width: 432; height: 960; on: true }

    function init() { lens.reset() }

    function test_zooms_in_around_the_fingers() {
        lens.toggle(300, 600)
        verify(lens.zoomed)
        compare(lens.factor, 2)
        // The point under the fingers comes to the screen centre.
        compare(lens.panX, 300 * 2 - 216)
        compare(lens.panY, 600 * 2 - 480)
        // Near a corner the view stops at the edge.
        lens.reset()
        lens.toggle(10, 10)
        compare(lens.panX, 0)
        compare(lens.panY, 0)
    }

    function test_never_shows_past_the_edges() {
        lens.toggle(430, 950)
        compare(lens.panX, 432)
        compare(lens.panY, 960)
        lens.panBy(-1000, -1000)
        compare(lens.panX, 432)
        compare(lens.panY, 960)
        lens.panBy(5000, 5000)
        compare(lens.panX, 0)
        compare(lens.panY, 0)
    }

    function test_drag_moves_the_view_with_the_fingers() {
        lens.toggle(216, 480)
        const x = lens.panX, y = lens.panY
        lens.panBy(30, -40)
        compare(lens.panX, x - 30)
        compare(lens.panY, y + 40)
    }

    function test_second_double_tap_zooms_out() {
        lens.toggle(216, 480)
        lens.toggle(216, 480)
        verify(!lens.zoomed)
        compare(lens.panX, 0)
        compare(lens.panY, 0)
    }

    function test_turning_it_off_zooms_out() {
        lens.toggle(216, 480)
        lens.on = false
        verify(!lens.zoomed)
        lens.on = true
    }

    function test_maps_a_screen_point_back() {
        lens.toggle(216, 480)
        const p = lens.toContent(216, 480)
        compare(p.x, (216 + lens.panX) / 2)
        compare(p.y, (480 + lens.panY) / 2)
    }

    // Two fingers lifted together count as one tap; two such taps close
    // together toggle the zoom where they were.
    function test_two_quick_two_finger_taps_toggle() {
        lens.twoFingerTap(1000, 300, 600)
        verify(!lens.zoomed)
        lens.twoFingerTap(1300, 300, 600)
        verify(lens.zoomed)
        compare(lens.panX, 300 * 2 - 216)
    }

    function test_slow_taps_do_nothing() {
        lens.twoFingerTap(1000, 300, 600)
        lens.twoFingerTap(2000, 300, 600)
        verify(!lens.zoomed)
        // ...but the second one can start a new pair.
        lens.twoFingerTap(2200, 300, 600)
        verify(lens.zoomed)
    }

    function test_zoomed_taps_use_the_screen_point() {
        lens.toggle(300, 600)
        lens.twoFingerTap(5000, 10, 10)
        lens.twoFingerTap(5200, 10, 10)
        verify(!lens.zoomed)
    }
}
