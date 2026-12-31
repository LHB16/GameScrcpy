#include "UhidMouse.h"

#include "AoaTouchSink.h"

#include <algorithm>
#include <cmath>
#include <limits>
#include <span>
#include <string>

namespace gs::app {

namespace {

void putSigned16(protocol::Bytes& report, std::size_t at, int value)
{
    constexpr int kMost = std::numeric_limits<std::int16_t>::max();
    const auto bits = static_cast<std::uint16_t>(static_cast<std::int16_t>(std::clamp(value, -kMost, kMost)));
    report[at] = static_cast<std::uint8_t>(bits & 0xFFU);
    report[at + 1] = static_cast<std::uint8_t>(bits >> 8U);
}

std::uint8_t signed8(int value)
{
    return static_cast<std::uint8_t>(static_cast<std::int8_t>(std::clamp(value, -127, 127)));
}

}

protocol::UhidCreate uhidMouseCreate()
{
    protocol::UhidCreate create;
    create.id = kUhidMouseId;
    create.vendorId = kUhidMouseVendor;
    create.productId = kUhidMouseProduct;
    create.name = std::string(kUhidMouseName);
    const std::span<const std::uint8_t> descriptor = aoaMouseDescriptor();
    create.reportDescriptor.assign(descriptor.begin(), descriptor.end());
    create.bus = protocol::UhidCreate::kBusUsb;
    return create;
}

protocol::UhidInput uhidMouseReport(std::uint8_t buttons, int dx, int dy, int vertical, int horizontal)
{
    protocol::UhidInput input;
    input.id = kUhidMouseId;
    input.report.assign(kUhidMouseReportSize, 0);
    input.report[0] = static_cast<std::uint8_t>(buttons & 0x1FU);
    putSigned16(input.report, 1, dx);
    putSigned16(input.report, 3, dy);
    input.report[5] = signed8(vertical);
    input.report[6] = signed8(horizontal);
    return input;
}

std::pair<double, double> unaccelerateMouse(double dx, double dy, double dtSeconds, double scale) noexcept
{
    const double scaledX = dx * scale;
    const double scaledY = dy * scale;
    if (!(dtSeconds > 0.0) || !std::isfinite(scaledX) || !std::isfinite(scaledY)) {
        return {0.0, 0.0};
    }
    const double distance = std::hypot(scaledX, scaledY);
    if (!(distance > 0.0)) {
        return {0.0, 0.0};
    }
    constexpr double kLow = 150.0;
    constexpr double kHigh = 1200.0;
    constexpr double kAccel = 3.0;
    const double speed = distance / dtSeconds;
    double rawSpeed = speed;
    if (speed >= kHigh * kAccel) {
        rawSpeed = speed / kAccel;
    } else if (speed > kLow) {
        constexpr double kSpan = (kHigh - kLow) / (kAccel - 1.0);
        constexpr double kLinear = kSpan - kLow;
        const double disc = kLinear * kLinear + 4.0 * kSpan * speed;
        rawSpeed = 0.5 * (-kLinear + std::sqrt(std::max(0.0, disc)));
    }
    const double factor = rawSpeed / speed;
    return {scaledX * factor, scaledY * factor};
}

}
