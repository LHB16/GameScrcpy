#include "gs/platform/SystemKeyCapture.h"

#include "gs/platform/Foreground.h"

#include <windows.h>

#include <atomic>
#include <future>
#include <mutex>
#include <thread>
#include <utility>

namespace gs::platform {

namespace {

constexpr std::uint32_t kMetaAltOn = 0x02;
constexpr std::uint32_t kMetaAltLeftOn = 0x10;
constexpr std::uint32_t kMetaAltRightOn = 0x20;
constexpr std::uint32_t kMetaShiftOn = 0x01;
constexpr std::uint32_t kMetaShiftLeftOn = 0x40;
constexpr std::uint32_t kMetaShiftRightOn = 0x80;
constexpr std::uint32_t kMetaCtrlOn = 0x1000;
constexpr std::uint32_t kMetaCtrlLeftOn = 0x2000;
constexpr std::uint32_t kMetaCtrlRightOn = 0x4000;
constexpr std::uint32_t kMetaMetaOn = 0x10000;
constexpr std::uint32_t kMetaMetaLeftOn = 0x20000;
constexpr std::uint32_t kMetaMetaRightOn = 0x40000;
constexpr std::uint32_t kMetaCapsLockOn = 0x100000;
constexpr std::uint32_t kMetaNumLockOn = 0x200000;
constexpr std::uint32_t kMetaScrollLockOn = 0x400000;

constexpr std::uint32_t kExtendedKeyFlag = 0x10000U;

std::uint32_t keyIdFor(std::uint32_t vkCode, bool extended) noexcept
{
    return vkCode | (extended ? kExtendedKeyFlag : 0U);
}

TrackedKeyKind trackedKeyKind(std::uint32_t vkCode) noexcept
{
    switch (vkCode) {
    case VK_LSHIFT:
        return TrackedKeyKind::ShiftLeft;
    case VK_RSHIFT:
        return TrackedKeyKind::ShiftRight;
    case VK_SHIFT:
        return TrackedKeyKind::Shift;
    case VK_LMENU:
        return TrackedKeyKind::AltLeft;
    case VK_RMENU:
        return TrackedKeyKind::AltRight;
    case VK_MENU:
        return TrackedKeyKind::Alt;
    case VK_LCONTROL:
        return TrackedKeyKind::CtrlLeft;
    case VK_RCONTROL:
        return TrackedKeyKind::CtrlRight;
    case VK_CONTROL:
        return TrackedKeyKind::Ctrl;
    case VK_LWIN:
        return TrackedKeyKind::MetaLeft;
    case VK_RWIN:
        return TrackedKeyKind::MetaRight;
    case VK_CAPITAL:
        return TrackedKeyKind::CapsLock;
    case VK_DELETE:
        return TrackedKeyKind::Delete;
    default:
        return TrackedKeyKind::Other;
    }
}

void updateModifier(KeyModifiers& mods, TrackedKeyKind kind, bool down) noexcept
{
    switch (kind) {
    case TrackedKeyKind::ShiftLeft:
        mods.shiftLeft = down;
        break;
    case TrackedKeyKind::ShiftRight:
        mods.shiftRight = down;
        break;
    case TrackedKeyKind::Shift:
        mods.shiftLeft = down;
        mods.shiftRight = down;
        break;
    case TrackedKeyKind::AltLeft:
        mods.altLeft = down;
        break;
    case TrackedKeyKind::AltRight:
        mods.altRight = down;
        break;
    case TrackedKeyKind::Alt:
        mods.altLeft = down;
        mods.altRight = down;
        break;
    case TrackedKeyKind::CtrlLeft:
        mods.ctrlLeft = down;
        break;
    case TrackedKeyKind::CtrlRight:
        mods.ctrlRight = down;
        break;
    case TrackedKeyKind::Ctrl:
        mods.ctrlLeft = down;
        mods.ctrlRight = down;
        break;
    case TrackedKeyKind::MetaLeft:
        mods.metaLeft = down;
        break;
    case TrackedKeyKind::MetaRight:
        mods.metaRight = down;
        break;
    default:
        break;
    }
}

KeyModifiers sampleLockStates(KeyModifiers mods) noexcept
{
    mods.capsLock = (GetKeyState(VK_CAPITAL) & 1) != 0;
    mods.numLock = (GetKeyState(VK_NUMLOCK) & 1) != 0;
    mods.scrollLock = (GetKeyState(VK_SCROLL) & 1) != 0;
    return mods;
}

KeyModifiers syncModifiers(KeyModifiers mods) noexcept
{
    mods.ctrlLeft = (GetAsyncKeyState(VK_LCONTROL) & 0x8000) != 0;
    mods.ctrlRight = (GetAsyncKeyState(VK_RCONTROL) & 0x8000) != 0;
    mods.altLeft = (GetAsyncKeyState(VK_LMENU) & 0x8000) != 0;
    mods.altRight = (GetAsyncKeyState(VK_RMENU) & 0x8000) != 0;
    mods.shiftLeft = (GetAsyncKeyState(VK_LSHIFT) & 0x8000) != 0;
    mods.shiftRight = (GetAsyncKeyState(VK_RSHIFT) & 0x8000) != 0;
    mods.metaLeft = (GetAsyncKeyState(VK_LWIN) & 0x8000) != 0;
    mods.metaRight = (GetAsyncKeyState(VK_RWIN) & 0x8000) != 0;
    return sampleLockStates(mods);
}

KeyStateSnapshot sampleKeyState() noexcept
{
    KeyStateSnapshot snapshot;
    snapshot.modifiers = syncModifiers({});
    snapshot.capsLockDown = (GetAsyncKeyState(VK_CAPITAL) & 0x8000) != 0;
    return snapshot;
}

void emitReleases(const SystemKeyCapture::KeyCallback& callback, const std::vector<ForwardedKeyEvent>& releases)
{
    if (!callback) {
        return;
    }
    for (const ForwardedKeyEvent& event : releases) {
        callback(event);
    }
}

}

std::uint32_t KeyModifiers::androidMetaState() const noexcept
{
    std::uint32_t meta = 0;
    if (shiftLeft || shiftRight) {
        meta |= kMetaShiftOn;
        if (shiftLeft) {
            meta |= kMetaShiftLeftOn;
        }
        if (shiftRight) {
            meta |= kMetaShiftRightOn;
        }
    }
    if (altLeft || altRight) {
        meta |= kMetaAltOn;
        if (altLeft) {
            meta |= kMetaAltLeftOn;
        }
        if (altRight) {
            meta |= kMetaAltRightOn;
        }
    }
    if (ctrlLeft || ctrlRight) {
        meta |= kMetaCtrlOn;
        if (ctrlLeft) {
            meta |= kMetaCtrlLeftOn;
        }
        if (ctrlRight) {
            meta |= kMetaCtrlRightOn;
        }
    }
    if (metaLeft || metaRight) {
        meta |= kMetaMetaOn;
        if (metaLeft) {
            meta |= kMetaMetaLeftOn;
        }
        if (metaRight) {
            meta |= kMetaMetaRightOn;
        }
    }
    if (capsLock) {
        meta |= kMetaCapsLockOn;
    }
    if (numLock) {
        meta |= kMetaNumLockOn;
    }
    if (scrollLock) {
        meta |= kMetaScrollLockOn;
    }
    return meta;
}

std::optional<std::uint32_t> androidKeycodeForVirtualKey(std::uint32_t vkCode, bool extended) noexcept
{
    if (vkCode >= 'A' && vkCode <= 'Z') {
        return 29U + (vkCode - 'A');
    }
    if (vkCode >= '0' && vkCode <= '9') {
        return 7U + (vkCode - '0');
    }
    if (vkCode >= VK_F1 && vkCode <= VK_F12) {
        return 131U + (vkCode - VK_F1);
    }
    if (vkCode >= VK_NUMPAD0 && vkCode <= VK_NUMPAD9) {
        return 144U + (vkCode - VK_NUMPAD0);
    }
    switch (vkCode) {
    case VK_BACK:
        return 67U;
    case VK_TAB:
        return 61U;
    case VK_RETURN:
        return extended ? 160U : 66U;
    case VK_ESCAPE:
        return 111U;
    case VK_SPACE:
        return 62U;
    case VK_PRIOR:
        return 92U;
    case VK_NEXT:
        return 93U;
    case VK_END:
        return 123U;
    case VK_HOME:
        return 122U;
    case VK_LEFT:
        return 21U;
    case VK_UP:
        return 19U;
    case VK_RIGHT:
        return 22U;
    case VK_DOWN:
        return 20U;
    case VK_INSERT:
        return 124U;
    case VK_DELETE:
        return 112U;
    case VK_SNAPSHOT:
        return 120U;
    case VK_PAUSE:
        return 121U;
    case VK_CAPITAL:
        return 115U;
    case VK_NUMLOCK:
        return 143U;
    case VK_SCROLL:
        return 116U;
    case VK_LSHIFT:
        return 59U;
    case VK_RSHIFT:
        return 60U;
    case VK_SHIFT:
        return 59U;
    case VK_LCONTROL:
        return 113U;
    case VK_RCONTROL:
        return 114U;
    case VK_CONTROL:
        return 113U;
    case VK_LMENU:
        return 57U;
    case VK_RMENU:
        return 58U;
    case VK_MENU:
        return 57U;
    case VK_LWIN:
        return 117U;
    case VK_RWIN:
        return 118U;
    case VK_APPS:
        return 82U;
    case VK_OEM_COMMA:
        return 55U;
    case VK_OEM_PERIOD:
        return 56U;
    case VK_OEM_MINUS:
        return 69U;
    case VK_OEM_PLUS:
        return 70U;
    case VK_OEM_4:
        return 71U;
    case VK_OEM_6:
        return 72U;
    case VK_OEM_5:
        return 73U;
    case VK_OEM_1:
        return 74U;
    case VK_OEM_7:
        return 75U;
    case VK_OEM_2:
        return 76U;
    case VK_OEM_3:
        return 68U;
    case VK_DIVIDE:
        return 154U;
    case VK_MULTIPLY:
        return 155U;
    case VK_SUBTRACT:
        return 156U;
    case VK_ADD:
        return 157U;
    case VK_DECIMAL:
        return 158U;
    case VK_VOLUME_UP:
        return 24U;
    case VK_VOLUME_DOWN:
        return 25U;
    case VK_VOLUME_MUTE:
        return 164U;
    default:
        return std::nullopt;
    }
}

bool isEscapeCaptureChord(std::uint32_t vkCode, bool down, const KeyModifiers& modifiers) noexcept
{
    return down && vkCode == VK_CAPITAL && modifiers.anyCtrl() && modifiers.anyAlt();
}

void SystemKeyTracker::beginTracking(const KeyStateSnapshot& initial) noexcept
{
    m_modifiers = initial.modifiers;
    m_held.clear();
    m_swallowed.clear();
    m_tracking = true;
    m_escaping = false;
    m_ignoreInitialCapsRepeat = initial.capsLockDown;
}

std::vector<ForwardedKeyEvent> SystemKeyTracker::takeHeldReleases()
{
    std::vector<ForwardedKeyEvent> releases;
    releases.reserve(m_held.size());
    for (const auto& [keycode, unused] : m_held) {
        (void)unused;
        releases.push_back(ForwardedKeyEvent{.keycode = keycode, .metaState = 0, .down = false, .repeat = 0});
    }
    m_held.clear();
    m_modifiers = {};
    return releases;
}

std::vector<ForwardedKeyEvent> SystemKeyTracker::releaseHeld()
{
    std::vector<ForwardedKeyEvent> releases = takeHeldReleases();
    m_swallowed.clear();
    m_tracking = false;
    m_escaping = false;
    m_ignoreInitialCapsRepeat = false;
    return releases;
}

HookKeyDecision SystemKeyTracker::handleKey(const HookKeyInput& input)
{
    m_modifiers.capsLock = input.capsLockOn;
    m_modifiers.numLock = input.numLockOn;
    m_modifiers.scrollLock = input.scrollLockOn;

    if (m_escaping) {
        if (input.down) {
            m_swallowed.insert(input.keyId);
            return {.action = HookKeyAction::Swallow};
        }
        return m_swallowed.erase(input.keyId) > 0 ? HookKeyDecision{.action = HookKeyAction::Swallow}
                                                  : HookKeyDecision{.action = HookKeyAction::PassThrough};
    }

    if (input.down && input.kind == TrackedKeyKind::Delete && m_modifiers.anyCtrl() && m_modifiers.anyAlt()) {
        return {.action = HookKeyAction::ReleaseAndPassThrough, .releases = releaseHeld()};
    }

    if (input.kind == TrackedKeyKind::CapsLock && m_ignoreInitialCapsRepeat) {
        if (input.down) {
            return {.action = HookKeyAction::Swallow};
        }
        m_ignoreInitialCapsRepeat = false;
    }

    if (input.down && input.kind == TrackedKeyKind::CapsLock && m_modifiers.anyCtrl() && m_modifiers.anyAlt()) {
        HookKeyDecision decision;
        decision.action = HookKeyAction::Escape;
        decision.releases = takeHeldReleases();
        m_swallowed.insert(input.keyId);
        m_escaping = true;
        return decision;
    }

    updateModifier(m_modifiers, input.kind, input.down);

    if (input.down) {
        m_swallowed.insert(input.keyId);
        if (!input.androidKeycode) {
            return {.action = HookKeyAction::Swallow};
        }
        auto [it, inserted] = m_held.emplace(*input.androidKeycode, 0);
        if (!inserted) {
            ++it->second;
        }
        return {.action = HookKeyAction::Forward,
                .event = ForwardedKeyEvent{.keycode = *input.androidKeycode,
                                           .metaState = m_modifiers.androidMetaState(),
                                           .down = true,
                                           .repeat = it->second}};
    }

    if (m_swallowed.erase(input.keyId) == 0) {
        return {.action = HookKeyAction::PassThrough};
    }
    if (!input.androidKeycode) {
        return {.action = HookKeyAction::Swallow};
    }
    m_held.erase(*input.androidKeycode);
    return {.action = HookKeyAction::Forward,
            .event = ForwardedKeyEvent{.keycode = *input.androidKeycode,
                                       .metaState = m_modifiers.androidMetaState(),
                                       .down = false,
                                       .repeat = 0}};
}

struct SystemKeyCapture::Impl {
    static inline std::atomic<Impl*> s_current{nullptr};

    std::mutex mutex;
    std::uintptr_t target = 0;
    std::uint64_t targetEpoch = 0;
    KeyCallback onKey;
    EscapeCallback onEscape;
    std::uint64_t seenEpoch = 0;
    SystemKeyTracker tracker;
    std::atomic<bool> active{false};
    std::atomic<DWORD> threadId{0};
    std::thread thread;

    static LRESULT CALLBACK hookProc(int code, WPARAM wParam, LPARAM lParam)
    {
        Impl* self = s_current.load(std::memory_order_acquire);
        if (self == nullptr || code != HC_ACTION || lParam == 0) {
            return CallNextHookEx(nullptr, code, wParam, lParam);
        }
        const auto* info = reinterpret_cast<const KBDLLHOOKSTRUCT*>(lParam);
        if ((info->flags & LLKHF_INJECTED) != 0) {
            return CallNextHookEx(nullptr, code, wParam, lParam);
        }

        std::uintptr_t targetWindow = 0;
        std::uint64_t epoch = 0;
        KeyCallback keyCallback;
        EscapeCallback escapeCallback;
        {
            const std::scoped_lock lock(self->mutex);
            targetWindow = self->target;
            epoch = self->targetEpoch;
            keyCallback = self->onKey;
            escapeCallback = self->onEscape;
        }
        if (self->seenEpoch != epoch) {
            emitReleases(keyCallback, self->tracker.releaseHeld());
            self->seenEpoch = epoch;
        }
        if (targetWindow == 0 || !isInFront(targetWindow)) {
            emitReleases(keyCallback, self->tracker.releaseHeld());
            return CallNextHookEx(nullptr, code, wParam, lParam);
        }

        const bool down = wParam == WM_KEYDOWN || wParam == WM_SYSKEYDOWN;
        const bool up = wParam == WM_KEYUP || wParam == WM_SYSKEYUP;
        if (!down && !up) {
            return CallNextHookEx(nullptr, code, wParam, lParam);
        }

        if (!self->tracker.tracking()) {
            self->tracker.beginTracking(sampleKeyState());
        }

        const std::uint32_t vk = info->vkCode;
        const bool extended = (info->flags & LLKHF_EXTENDED) != 0;
        const HookKeyDecision decision = self->tracker.handleKey(HookKeyInput{
            .keyId = keyIdFor(vk, extended),
            .kind = trackedKeyKind(vk),
            .androidKeycode = androidKeycodeForVirtualKey(vk, extended),
            .down = down,
            .capsLockOn = (GetKeyState(VK_CAPITAL) & 1) != 0,
            .numLockOn = (GetKeyState(VK_NUMLOCK) & 1) != 0,
            .scrollLockOn = (GetKeyState(VK_SCROLL) & 1) != 0,
        });

        switch (decision.action) {
        case HookKeyAction::PassThrough:
            return CallNextHookEx(nullptr, code, wParam, lParam);
        case HookKeyAction::ReleaseAndPassThrough:
            emitReleases(keyCallback, decision.releases);
            return CallNextHookEx(nullptr, code, wParam, lParam);
        case HookKeyAction::Swallow:
            return 1;
        case HookKeyAction::Forward:
            if (keyCallback) {
                keyCallback(decision.event);
            }
            return 1;
        case HookKeyAction::Escape:
            emitReleases(keyCallback, decision.releases);
            if (escapeCallback) {
                escapeCallback();
            }
            return 1;
        }
        return CallNextHookEx(nullptr, code, wParam, lParam);
    }

    void run(std::promise<void> ready)
    {
        MSG msg{};
        PeekMessageW(&msg, nullptr, WM_USER, WM_USER, PM_NOREMOVE);
        threadId.store(GetCurrentThreadId(), std::memory_order_release);
        s_current.store(this, std::memory_order_release);
        HHOOK hook = SetWindowsHookExW(WH_KEYBOARD_LL, &Impl::hookProc, GetModuleHandleW(nullptr), 0);
        active.store(hook != nullptr, std::memory_order_release);
        ready.set_value();
        if (hook != nullptr) {
            while (GetMessageW(&msg, nullptr, 0, 0) > 0) {
                TranslateMessage(&msg);
                DispatchMessageW(&msg);
            }
            UnhookWindowsHookEx(hook);
        }
        KeyCallback keyCallback;
        {
            const std::scoped_lock lock(mutex);
            keyCallback = onKey;
        }
        emitReleases(keyCallback, tracker.releaseHeld());
        active.store(false, std::memory_order_release);
        s_current.store(nullptr, std::memory_order_release);
        threadId.store(0, std::memory_order_release);
    }
};

SystemKeyCapture::SystemKeyCapture()
    : m_impl(std::make_unique<Impl>())
{
}

SystemKeyCapture::~SystemKeyCapture()
{
    stop();
}

void SystemKeyCapture::setTarget(std::uintptr_t window, KeyCallback onKey, EscapeCallback onEscape)
{
    if (window == 0) {
        stop();
        return;
    }
    {
        const std::scoped_lock lock(m_impl->mutex);
        if (m_impl->target != window) {
            m_impl->target = window;
            ++m_impl->targetEpoch;
        }
        m_impl->onKey = std::move(onKey);
        m_impl->onEscape = std::move(onEscape);
    }
    if (!m_impl->thread.joinable()) {
        std::promise<void> ready;
        std::future<void> started = ready.get_future();
        m_impl->thread = std::thread([impl = m_impl.get(), p = std::move(ready)]() mutable { impl->run(std::move(p)); });
        started.wait();
    }
}

void SystemKeyCapture::stop()
{
    {
        const std::scoped_lock lock(m_impl->mutex);
        m_impl->target = 0;
        ++m_impl->targetEpoch;
    }
    if (const DWORD tid = m_impl->threadId.load(std::memory_order_acquire); tid != 0) {
        PostThreadMessageW(tid, WM_QUIT, 0, 0);
    }
    if (m_impl->thread.joinable()) {
        m_impl->thread.join();
    }
    {
        const std::scoped_lock lock(m_impl->mutex);
        m_impl->onKey = {};
        m_impl->onEscape = {};
    }
}

bool SystemKeyCapture::active() const noexcept
{
    return m_impl->active.load(std::memory_order_acquire);
}

}
