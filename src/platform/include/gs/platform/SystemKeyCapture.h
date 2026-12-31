#pragma once

#include <cstdint>
#include <functional>
#include <memory>
#include <optional>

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
