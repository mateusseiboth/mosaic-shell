import QtQuick
import QtTest
import Mosaic.Keyboard

// The space bar's two tricks, as on the phone: two quick spaces after a word
// become ". ", and sliding a finger along the bar moves the cursor.
TestCase {
    name: "SpaceGestures"

    function test_second_quick_space_after_a_word_makes_a_period() {
        verify(Gestures.isDoubleSpacePeriod("Olá ", 300))
        verify(Gestures.isDoubleSpacePeriod("tudo bem2 ", 900))
        verify(Gestures.isDoubleSpacePeriod("(isso) ", 200))
    }

    function test_slow_second_space_is_just_a_space() {
        verify(!Gestures.isDoubleSpacePeriod("Olá ", 1500))
    }

    function test_needs_a_word_right_before_the_space() {
        verify(!Gestures.isDoubleSpacePeriod("", 100))
        verify(!Gestures.isDoubleSpacePeriod(" ", 100))
        verify(!Gestures.isDoubleSpacePeriod("Olá  ", 100))
        verify(!Gestures.isDoubleSpacePeriod("Olá. ", 100))
        verify(!Gestures.isDoubleSpacePeriod("Olá, ", 100))
        verify(!Gestures.isDoubleSpacePeriod("Olá?", 100))
        verify(!Gestures.isDoubleSpacePeriod("Olá\n", 100))
    }

    function test_no_earlier_space_means_no_period() {
        verify(!Gestures.isDoubleSpacePeriod("Olá ", -1))
    }

    function test_cursor_steps_follow_the_finger() {
        compare(Gestures.cursorSteps(0, 12), 0)
        compare(Gestures.cursorSteps(11, 12), 0)
        compare(Gestures.cursorSteps(12, 12), 1)
        compare(Gestures.cursorSteps(37, 12), 3)
        compare(Gestures.cursorSteps(-25, 12), -2)
        compare(Gestures.cursorSteps(-5, 12), 0)
    }

    function test_drag_starts_only_past_the_slop() {
        verify(!Gestures.isCursorDrag(14))
        verify(Gestures.isCursorDrag(26))
        verify(Gestures.isCursorDrag(-30))
    }
}
