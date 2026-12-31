#include "gs/platform/Cursor.h"

#include <windows.h>

#include <algorithm>
#include <cmath>

namespace gs::platform {

std::optional<ScreenArea> clientArea(std::uintptr_t window) noexcept
{
    const auto handle = reinterpret_cast<HWND>(window);
    RECT client{};
    if (handle == nullptr || !GetClientRect(handle, &client) || client.right <= client.left ||
        client.bottom <= client.top) {
        return std::nullopt;
    }
    POINT topLeft{client.left, client.top};
    if (!ClientToScreen(handle, &topLeft)) {
        return std::nullopt;
    }
    return ScreenArea{topLeft.x, topLeft.y, client.right - client.left, client.bottom - client.top};
}

std::optional<ScreenPoint> cursorPosition() noexcept
{
    POINT point{};
    if (!GetCursorPos(&point)) {
        return std::nullopt;
    }
    return ScreenPoint{point.x, point.y};
}

std::optional<ScreenArea> pinnedArea(const ScreenArea& client, double x, double y) noexcept
{
    if (client.width <= 0 || client.height <= 0 || !std::isfinite(x) || !std::isfinite(y)) {
        return std::nullopt;
    }
    const auto at = [](int origin, int size, double fraction) {
        const long offset = std::lround(size * std::clamp(fraction, 0.0, 1.0));
        return origin + static_cast<int>(std::min<long>(offset, size - 1));
    };
    return ScreenArea{at(client.x, client.width, x), at(client.y, client.height, y), 1, 1};
}

bool pinCursorInClientArea(std::uintptr_t window, double x, double y) noexcept
{
    const std::optional<ScreenArea> client = clientArea(window);
    const std::optional<ScreenArea> pin = client ? pinnedArea(*client, x, y) : std::nullopt;
    if (!pin) {
        return false;
    }
    if (clipMatches(*pin)) {
        return true;
    }
    const RECT area{pin->x, pin->y, pin->x + pin->width, pin->y + pin->height};
    return ClipCursor(&area) != FALSE;
}

std::optional<ScreenArea> confinedArea(const ScreenArea& client, const AreaShare& share) noexcept
{
    if (client.width <= 0 || client.height <= 0 || !std::isfinite(share.left) || !std::isfinite(share.top) ||
        !std::isfinite(share.width) || !std::isfinite(share.height) || share.width <= 0.0 || share.height <= 0.0) {
        return std::nullopt;
    }
    const double clampedLeft = std::clamp(share.left, 0.0, 1.0);
    const double clampedTop = std::clamp(share.top, 0.0, 1.0);
    const double clampedRight = std::clamp(share.left + share.width, clampedLeft, 1.0);
    const double clampedBottom = std::clamp(share.top + share.height, clampedTop, 1.0);
    const int left = client.x + static_cast<int>(std::min<long>(std::lround(client.width * clampedLeft), client.width - 1));
    const int top = client.y + static_cast<int>(std::min<long>(std::lround(client.height * clampedTop), client.height - 1));
    const int right = std::max(left + 1,
                               client.x + static_cast<int>(std::clamp<long>(std::lround(client.width * clampedRight), 1, client.width)));
    const int bottom = std::max(top + 1,
                                client.y + static_cast<int>(std::clamp<long>(std::lround(client.height * clampedBottom), 1, client.height)));
    return ScreenArea{left, top, right - left, bottom - top};
}

bool confineCursorInClientArea(std::uintptr_t window, const AreaShare& share) noexcept
{
    const std::optional<ScreenArea> client = clientArea(window);
    const std::optional<ScreenArea> box = client ? confinedArea(*client, share) : std::nullopt;
    if (!box) {
        return false;
    }
    if (clipMatches(*box)) {
        return true;
    }
    const RECT area{box->x, box->y, box->x + box->width, box->y + box->height};
    return ClipCursor(&area) != FALSE;
}

void releaseCursorClip() noexcept
{
    ClipCursor(nullptr);
}

bool clipMatches(const ScreenArea& area) noexcept
{
    RECT current{};
    if (!GetClipCursor(&current)) {
        return false;
    }
    return current.left == area.x && current.top == area.y && current.right == area.x + area.width &&
           current.bottom == area.y + area.height;
}

CaptionHover captionHoverOf(const void* message, std::uintptr_t window) noexcept
{
    const auto* msg = static_cast<const MSG*>(message);
    const auto handle = reinterpret_cast<HWND>(window);
    if (msg == nullptr || handle == nullptr || msg->hwnd != handle) {
        return CaptionHover::Unrelated;
    }
    switch (msg->message) {
    case WM_NCMOUSEMOVE:
        if (msg->wParam == HTCAPTION) {
            TRACKMOUSEEVENT track{sizeof(track), TME_LEAVE | TME_NONCLIENT, handle, 0};
            TrackMouseEvent(&track);
            return CaptionHover::Over;
        }
        return CaptionHover::Off;
    case WM_NCMOUSELEAVE:
    case WM_MOUSEMOVE:
    case WM_NCLBUTTONDOWN:
    case WM_NCRBUTTONDOWN:
        return CaptionHover::Off;
    default:
        return CaptionHover::Unrelated;
    }
}

bool pointerOnCaption(std::uintptr_t window) noexcept
{
    const auto handle = reinterpret_cast<HWND>(window);
    POINT point{};
    if (handle == nullptr || !GetCursorPos(&point) || GetAncestor(WindowFromPoint(point), GA_ROOT) != handle) {
        return false;
    }
    const LPARAM at = static_cast<LPARAM>((static_cast<std::uint32_t>(point.y & 0xFFFF) << 16) |
                                          static_cast<std::uint32_t>(point.x & 0xFFFF));
    return SendMessageW(handle, WM_NCHITTEST, 0, at) == HTCAPTION;
}

}
