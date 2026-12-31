#include <gs/platform/Cursor.h>

#include <doctest/doctest.h>

#include <windows.h>

#include <limits>

using gs::platform::AreaShare;
using gs::platform::clipMatches;
using gs::platform::confinedArea;
using gs::platform::pinnedArea;
using gs::platform::releaseCursorClip;
using gs::platform::ScreenArea;

TEST_CASE("ADR-0069: a locked view pins the cursor to one pixel at a share of the window, never outside it")
{
    const ScreenArea client{100, 200, 800, 600};
    const std::optional<ScreenArea> middle = pinnedArea(client, 0.5, 0.5);
    REQUIRE(middle.has_value());
    CHECK(middle->x == 500);
    CHECK(middle->y == 500);
    CHECK(middle->width == 1);
    CHECK(middle->height == 1);

    const std::optional<ScreenArea> corner = pinnedArea(client, 1.0, 1.0);
    REQUIRE(corner.has_value());
    CHECK(corner->x == 899);
    CHECK(corner->y == 799);

    const std::optional<ScreenArea> outside = pinnedArea(client, -0.5, 2.0);
    REQUIRE(outside.has_value());
    CHECK(outside->x == 100);
    CHECK(outside->y == 799);

    CHECK_FALSE(pinnedArea(ScreenArea{0, 0, 0, 600}, 0.5, 0.5).has_value());
    CHECK_FALSE(pinnedArea(client, std::numeric_limits<double>::quiet_NaN(), 0.5).has_value());
}

TEST_CASE("R12: the clip is only the wanted pixel, so one the system cleared or another program took is seen as gone")
{
    const RECT wanted{120, 240, 121, 241};
    const ScreenArea wantedArea{120, 240, 1, 1};
    releaseCursorClip();
    CHECK_FALSE(clipMatches(wantedArea));

    REQUIRE(ClipCursor(&wanted) != FALSE);
    CHECK(clipMatches(wantedArea));
    CHECK_FALSE(clipMatches(ScreenArea{120, 240, 2, 1}));

    releaseCursorClip();
    CHECK_FALSE(clipMatches(wantedArea));
}

TEST_CASE("cursor confinement clamps a share rect inside the client area")
{
    const ScreenArea client{100, 200, 1000, 500};
    const std::optional<ScreenArea> inner = confinedArea(client, AreaShare{0.1, 0.2, 0.8, 0.6});
    REQUIRE(inner.has_value());
    CHECK(inner->x == 200);
    CHECK(inner->y == 300);
    CHECK(inner->width == 800);
    CHECK(inner->height == 300);

    const std::optional<ScreenArea> clamped = confinedArea(client, AreaShare{-0.5, 0.0, 2.0, 2.0});
    REQUIRE(clamped.has_value());
    CHECK(clamped->x == 100);
    CHECK(clamped->y == 200);
    CHECK(clamped->width == 1000);
    CHECK(clamped->height == 500);

    CHECK_FALSE(confinedArea(client, AreaShare{0.0, 0.0, 0.0, 1.0}).has_value());
    CHECK_FALSE(confinedArea(ScreenArea{0, 0, 0, 500}, AreaShare{0.0, 0.0, 1.0, 1.0}).has_value());
}
