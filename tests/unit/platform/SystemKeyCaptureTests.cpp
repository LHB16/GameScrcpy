#include <gs/platform/SystemKeyCapture.h>

#include <doctest/doctest.h>

#include <windows.h>

using gs::platform::androidKeycodeForVirtualKey;
using gs::platform::isEscapeCaptureChord;
using gs::platform::KeyModifiers;

TEST_CASE("SystemKeyCapture maps Windows virtual keys to Android keycodes")
{
    CHECK(androidKeycodeForVirtualKey('A') == 29U);
    CHECK(androidKeycodeForVirtualKey('Z') == 54U);
    CHECK(androidKeycodeForVirtualKey('0') == 7U);
    CHECK(androidKeycodeForVirtualKey('9') == 16U);
    CHECK(androidKeycodeForVirtualKey(VK_TAB) == 61U);
    CHECK(androidKeycodeForVirtualKey(VK_LMENU) == 57U);
    CHECK(androidKeycodeForVirtualKey(VK_RMENU) == 58U);
    CHECK(androidKeycodeForVirtualKey(VK_LWIN) == 117U);
    CHECK(androidKeycodeForVirtualKey(VK_RWIN) == 118U);
    CHECK(androidKeycodeForVirtualKey(VK_ESCAPE) == 111U);
    CHECK(androidKeycodeForVirtualKey(VK_CAPITAL) == 115U);
    CHECK(androidKeycodeForVirtualKey(VK_F1) == 131U);
    CHECK(androidKeycodeForVirtualKey(VK_F12) == 142U);
    CHECK(androidKeycodeForVirtualKey(VK_RETURN, false) == 66U);
    CHECK(androidKeycodeForVirtualKey(VK_RETURN, true) == 160U);
}

TEST_CASE("SystemKeyCapture encodes Alt+Tab modifiers and detects Ctrl+Alt+CapsLock escape")
{
    KeyModifiers altTab;
    altTab.altLeft = true;
    CHECK(altTab.androidMetaState() == (0x02U | 0x10U));
    CHECK_FALSE(isEscapeCaptureChord(VK_TAB, true, altTab));
    CHECK_FALSE(isEscapeCaptureChord(VK_CAPITAL, true, altTab));

    KeyModifiers escape;
    escape.ctrlLeft = true;
    escape.altLeft = true;
    CHECK(isEscapeCaptureChord(VK_CAPITAL, true, escape));
    CHECK_FALSE(isEscapeCaptureChord(VK_CAPITAL, false, escape));
    CHECK_FALSE(isEscapeCaptureChord(VK_DELETE, true, escape));
}
