#include <gs/platform/SystemKeyCapture.h>

#include <doctest/doctest.h>

#include <windows.h>

#include <algorithm>

using gs::platform::androidKeycodeForVirtualKey;
using gs::platform::HookKeyAction;
using gs::platform::HookKeyDecision;
using gs::platform::HookKeyInput;
using gs::platform::isEscapeCaptureChord;
using gs::platform::KeyModifiers;
using gs::platform::KeyStateSnapshot;
using gs::platform::SystemKeyTracker;
using gs::platform::TrackedKeyKind;

namespace {

HookKeyInput makeInput(std::uint32_t vk, TrackedKeyKind kind, bool down, bool extended = false)
{
    return HookKeyInput{
        .keyId = vk | (extended ? 0x10000U : 0U),
        .kind = kind,
        .androidKeycode = androidKeycodeForVirtualKey(vk, extended),
        .down = down,
    };
}

}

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

TEST_CASE("SystemKeyTracker escapes on Alt+Ctrl+CapsLock and Ctrl+Alt+CapsLock without OS modifier state")
{
    for (const bool altFirst : {true, false}) {
        SystemKeyTracker tracker;
        tracker.beginTracking({});

        const HookKeyDecision first =
            altFirst ? tracker.handleKey(makeInput(VK_LMENU, TrackedKeyKind::AltLeft, true))
                     : tracker.handleKey(makeInput(VK_LCONTROL, TrackedKeyKind::CtrlLeft, true));
        REQUIRE(first.action == HookKeyAction::Forward);

        const HookKeyDecision second =
            altFirst ? tracker.handleKey(makeInput(VK_LCONTROL, TrackedKeyKind::CtrlLeft, true))
                     : tracker.handleKey(makeInput(VK_LMENU, TrackedKeyKind::AltLeft, true));
        REQUIRE(second.action == HookKeyAction::Forward);
        CHECK((second.event.metaState & 0x02U) != 0U);
        CHECK((second.event.metaState & 0x1000U) != 0U);

        const HookKeyDecision escape = tracker.handleKey(makeInput(VK_CAPITAL, TrackedKeyKind::CapsLock, true));
        REQUIRE(escape.action == HookKeyAction::Escape);
        CHECK(escape.releases.size() == 2U);
        CHECK(std::ranges::any_of(escape.releases, [](const auto& ev) { return ev.keycode == 57U && !ev.down; }));
        CHECK(std::ranges::any_of(escape.releases, [](const auto& ev) { return ev.keycode == 113U && !ev.down; }));
        CHECK(tracker.escaping());

        CHECK(tracker.handleKey(makeInput(VK_CAPITAL, TrackedKeyKind::CapsLock, true)).action ==
              HookKeyAction::Swallow);
        CHECK(tracker.handleKey(makeInput(VK_CAPITAL, TrackedKeyKind::CapsLock, false)).action ==
              HookKeyAction::Swallow);
        CHECK(tracker.handleKey(makeInput(VK_LMENU, TrackedKeyKind::AltLeft, false)).action ==
              HookKeyAction::Swallow);
        CHECK(tracker.handleKey(makeInput(VK_LCONTROL, TrackedKeyKind::CtrlLeft, false)).action ==
              HookKeyAction::Swallow);
    }
}

TEST_CASE("SystemKeyTracker preserves right modifiers for escape, Alt+Tab, and Ctrl+Alt+Delete")
{
    SystemKeyTracker tracker;
    tracker.beginTracking({});

    REQUIRE(tracker.handleKey(makeInput(VK_RMENU, TrackedKeyKind::AltRight, true, true)).action ==
            HookKeyAction::Forward);
    const HookKeyDecision tab = tracker.handleKey(makeInput(VK_TAB, TrackedKeyKind::Other, true));
    REQUIRE(tab.action == HookKeyAction::Forward);
    CHECK((tab.event.metaState & (0x02U | 0x20U)) == (0x02U | 0x20U));
    CHECK(tracker.handleKey(makeInput(VK_TAB, TrackedKeyKind::Other, false)).action == HookKeyAction::Forward);

    REQUIRE(tracker.handleKey(makeInput(VK_RCONTROL, TrackedKeyKind::CtrlRight, true, true)).action ==
            HookKeyAction::Forward);
    const HookKeyDecision sas = tracker.handleKey(makeInput(VK_DELETE, TrackedKeyKind::Delete, true, true));
    REQUIRE(sas.action == HookKeyAction::ReleaseAndPassThrough);
    CHECK(sas.releases.size() == 2U);
    CHECK_FALSE(tracker.tracking());

    tracker.beginTracking({});
    REQUIRE(tracker.handleKey(makeInput(VK_RCONTROL, TrackedKeyKind::CtrlRight, true, true)).action ==
            HookKeyAction::Forward);
    REQUIRE(tracker.handleKey(makeInput(VK_RMENU, TrackedKeyKind::AltRight, true, true)).action ==
            HookKeyAction::Forward);
    CHECK(tracker.handleKey(makeInput(VK_CAPITAL, TrackedKeyKind::CapsLock, true)).action == HookKeyAction::Escape);
}

TEST_CASE("SystemKeyTracker passes through pre-held keyups and ignores initial CapsLock repeat")
{
    SystemKeyTracker tracker;
    KeyStateSnapshot initial;
    initial.modifiers.ctrlLeft = true;
    initial.modifiers.altLeft = true;
    initial.capsLockDown = true;
    tracker.beginTracking(initial);

    CHECK(tracker.handleKey(makeInput(VK_CAPITAL, TrackedKeyKind::CapsLock, true)).action == HookKeyAction::Swallow);
    CHECK(tracker.handleKey(makeInput(VK_CAPITAL, TrackedKeyKind::CapsLock, false)).action ==
          HookKeyAction::PassThrough);

    const HookKeyDecision escape = tracker.handleKey(makeInput(VK_CAPITAL, TrackedKeyKind::CapsLock, true));
    REQUIRE(escape.action == HookKeyAction::Escape);
    CHECK(escape.releases.empty());

    CHECK(tracker.handleKey(makeInput(VK_CAPITAL, TrackedKeyKind::CapsLock, false)).action ==
          HookKeyAction::Swallow);
    CHECK(tracker.handleKey(makeInput(VK_LMENU, TrackedKeyKind::AltLeft, false)).action ==
          HookKeyAction::PassThrough);
    CHECK(tracker.handleKey(makeInput(VK_LCONTROL, TrackedKeyKind::CtrlLeft, false)).action ==
          HookKeyAction::PassThrough);
}
