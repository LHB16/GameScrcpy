#pragma once

#include <cstdint>
#include <functional>
#include <map>
#include <memory>
#include <optional>
#include <set>
#include <vector>

namespace gs::platform {

struct ForwardedKeyEvent {
    std::uint32_t keycode = 0;
    std::uint32_t metaState = 0;
    bool down = false;
    int repeat = 0;

    friend bool operator==(const ForwardedKeyEvent&, const ForwardedKeyEvent&) = default;
};

struct KeyModifiers {
    bool shiftLeft = false;
    bool shiftRight = false;
    bool altLeft = false;
    bool altRight = false;
    bool ctrlLeft = false;
    bool ctrlRight = false;
    bool metaLeft = false;
    bool metaRight = false;
    bool capsLock = false;
    bool numLock = false;
    bool scrollLock = false;

    [[nodiscard]] bool anyCtrl() const noexcept { return ctrlLeft || ctrlRight; }
    [[nodiscard]] bool anyAlt() const noexcept { return altLeft || altRight; }
    [[nodiscard]] std::uint32_t androidMetaState() const noexcept;
};

[[nodiscard]] std::optional<std::uint32_t> androidKeycodeForVirtualKey(std::uint32_t vkCode,
                                                                       bool extended = false) noexcept;
[[nodiscard]] bool isEscapeCaptureChord(std::uint32_t vkCode, bool down, const KeyModifiers& modifiers) noexcept;

enum class TrackedKeyKind : std::uint8_t {
    Other,
    ShiftLeft,
    ShiftRight,
    Shift,
    AltLeft,
    AltRight,
    Alt,
    CtrlLeft,
    CtrlRight,
    Ctrl,
    MetaLeft,
    MetaRight,
    CapsLock,
    Delete,
};

enum class HookKeyAction : std::uint8_t {
    PassThrough,
    Swallow,
    Forward,
    Escape,
    ReleaseAndPassThrough,
};

struct KeyStateSnapshot {
    KeyModifiers modifiers{};
    bool capsLockDown = false;
};

struct HookKeyInput {
    std::uint32_t keyId = 0;
    TrackedKeyKind kind = TrackedKeyKind::Other;
    std::optional<std::uint32_t> androidKeycode;
    bool down = false;
    bool capsLockOn = false;
    bool numLockOn = false;
    bool scrollLockOn = false;
};

struct HookKeyDecision {
    HookKeyAction action = HookKeyAction::PassThrough;
    ForwardedKeyEvent event{};
    std::vector<ForwardedKeyEvent> releases;
};

class SystemKeyTracker final
{
public:
    void beginTracking(const KeyStateSnapshot& initial) noexcept;
    [[nodiscard]] bool tracking() const noexcept { return m_tracking; }
    [[nodiscard]] bool escaping() const noexcept { return m_escaping; }
    [[nodiscard]] const KeyModifiers& modifiers() const noexcept { return m_modifiers; }
    [[nodiscard]] HookKeyDecision handleKey(const HookKeyInput& input);
    [[nodiscard]] std::vector<ForwardedKeyEvent> releaseHeld();

private:
    [[nodiscard]] std::vector<ForwardedKeyEvent> takeHeldReleases();

    KeyModifiers m_modifiers{};
    std::map<std::uint32_t, int> m_held;
    std::set<std::uint32_t> m_swallowed;
    bool m_tracking = false;
    bool m_escaping = false;
    bool m_ignoreInitialCapsRepeat = false;
};

class SystemKeyCapture final
{
public:
    using KeyCallback = std::function<void(const ForwardedKeyEvent&)>;
    using EscapeCallback = std::function<void()>;

    SystemKeyCapture();
    ~SystemKeyCapture();

    SystemKeyCapture(const SystemKeyCapture&) = delete;
    SystemKeyCapture& operator=(const SystemKeyCapture&) = delete;

    void setTarget(std::uintptr_t window, KeyCallback onKey, EscapeCallback onEscape);
    void stop();
    [[nodiscard]] bool active() const noexcept;

private:
    struct Impl;
    std::unique_ptr<Impl> m_impl;
};

}
