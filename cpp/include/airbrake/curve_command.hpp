// Mode 5 airbrake law: reference-curve command (review item CTL-04, decision 22).
//
// C++ counterpart of Navigation/functions/aux_Rocket/rocketAirbrakeCurveCommand.m.
// Hand-written and stable; the launch-specific tables come from a generated
// header (reference_curves.hpp, written by rocketAirbrakeExportCurves.m).
//
// The law (a 2025 EuRoC technical report, section 3.7.5.2): two curves give,
// at each height above the pad, the upward speed from which a coast with the
// airbrakes CLOSED or fully OPEN peaks exactly at the target. Every
// controller update (10 Hz) the estimated upward speed is interpolated
// between them:
//   fraction = (v - vClosed(h)) / (vOpen(h) - vClosed(h)),
//   level    = fraction clamped to [0, 1].
// Below the closed curve even closed brakes fall short (level 0); above the
// open curve even fully open brakes overshoot (level 1). Above the target
// height both curves are zero, so any upward speed opens fully.
//
// Differences from the MATLAB function, on purpose for flight code:
//  - non-finite inputs return level 0 with status Invalid (the MATLAB block
//    asserts instead);
//  - single precision throughout (the tables are float32).
// The gates (coast detected, Mach < MaxMach, descent stop) and the actuator
// rate limit are NOT in this header; they belong to the caller.
//
// Requires C++17 (inline variables, constexpr loops). No heap, no exceptions,
// no global state.
#pragma once

#include <array>
#include <cstddef>
#include <cstdint>
#include <cstring>

namespace airbrake {

// Tables of one launch configuration, on a uniform height grid from 0 to
// targetAglM (n points, so the grid step is targetAglM / (n - 1)).
template <std::size_t N>
struct CurveTable {
    float targetAglM;           // target apogee above the pad [m]
    float launchAltitudeMslM;   // surveyed pad altitude the curves were built for [m]
    std::array<float, N> speedClosedMps;  // closed-brake curve [m/s]
    std::array<float, N> speedOpenMps;    // open-brake curve [m/s]
    std::uint32_t crc32;        // CRC-32 of the table bytes (see tableCrc32)
};

enum class CurveStatus : std::uint8_t {
    Invalid = 0,      // non-finite input: brakes closed
    Inside = 1,       // between the curves: interpolated level
    BelowClosed = 2,  // even closed brakes fall short: level 0
    AboveOpen = 3     // even fully open brakes overshoot: level 1
};

struct CurveCommand {
    float level;           // commanded deployment [0, 1]
    float fraction;        // unclamped interpolation fraction
    float speedClosedMps;  // closed curve at the height
    float speedOpenMps;    // open curve at the height
    CurveStatus status;
};

namespace detail {
constexpr bool isFinite(float x) {
    return x == x && x <= 3.4028235e38f && x >= -3.4028235e38f;
}
}  // namespace detail

// Compile-time sanity check of a table: at least two points, positive
// target, finite non-negative speeds, open curve never below the closed one,
// both zero at the target.
template <std::size_t N>
constexpr bool curvesValid(const CurveTable<N>& t) {
    if (N < 2 || !(t.targetAglM > 0.0f) || !detail::isFinite(t.targetAglM) ||
        !detail::isFinite(t.launchAltitudeMslM)) {
        return false;
    }
    for (std::size_t i = 0; i < N; ++i) {
        const float c = t.speedClosedMps[i];
        const float o = t.speedOpenMps[i];
        if (!detail::isFinite(c) || !detail::isFinite(o) || c < 0.0f || o + 1e-4f < c) {
            return false;
        }
    }
    return t.speedClosedMps[N - 1] == 0.0f && t.speedOpenMps[N - 1] == 0.0f;
}

// CRC-32 (IEEE 802.3, reflected, polynomial 0xEDB88320) of raw bytes.
inline std::uint32_t crc32(const unsigned char* data, std::size_t size,
                           std::uint32_t crc = 0xFFFFFFFFu) {
    for (std::size_t i = 0; i < size; ++i) {
        crc ^= data[i];
        for (int k = 0; k < 8; ++k) {
            crc = (crc >> 1) ^ (0xEDB88320u & (0u - (crc & 1u)));
        }
    }
    return crc;
}

// CRC-32 over targetAglM, launchAltitudeMslM, speedClosedMps, speedOpenMps,
// as little-endian IEEE float32 bytes in that order (the exporter's order).
template <std::size_t N>
std::uint32_t tableCrc32(const CurveTable<N>& t) {
    std::uint32_t crc = 0xFFFFFFFFu;
    unsigned char bytes[4];
    auto feed = [&](float x) {
        std::memcpy(bytes, &x, 4);
        crc = crc32(bytes, 4, crc);
    };
    feed(t.targetAglM);
    feed(t.launchAltitudeMslM);
    for (float x : t.speedClosedMps) feed(x);
    for (float x : t.speedOpenMps) feed(x);
    return crc ^ 0xFFFFFFFFu;
}

// Boot-time integrity check: recompute the CRC and compare with the stored one.
template <std::size_t N>
bool checksumOk(const CurveTable<N>& t) {
    return tableCrc32(t) == t.crc32;
}

// Mode 5 command at the estimated height above the pad [m] and upward
// speed [m/s]. Same arithmetic as rocketAirbrakeCurveCommand.m.
template <std::size_t N>
CurveCommand curveCommand(const CurveTable<N>& t, float heightAglM, float speedUpMps) noexcept {
    CurveCommand out{0.0f, 0.0f, 0.0f, 0.0f, CurveStatus::Invalid};
    if (!detail::isFinite(heightAglM) || !detail::isFinite(speedUpMps)) {
        return out;
    }
    const float top = t.targetAglM;
    float vClosed = 0.0f;
    float vOpen = 0.0f;
    if (heightAglM < top) {
        const float h = heightAglM > 0.0f ? heightAglM : 0.0f;
        const float x = h / top * static_cast<float>(N - 1);
        std::size_t i = static_cast<std::size_t>(x);  // floor, x >= 0
        if (i > N - 2) i = N - 2;
        const float f = x - static_cast<float>(i);
        vClosed = (1.0f - f) * t.speedClosedMps[i] + f * t.speedClosedMps[i + 1];
        vOpen = (1.0f - f) * t.speedOpenMps[i] + f * t.speedOpenMps[i + 1];
    }
    const float band = vOpen - vClosed;
    float fraction;
    if (band > 1e-6f) {
        fraction = (speedUpMps - vClosed) / band;
    } else {
        fraction = speedUpMps > vClosed ? 1.0f : 0.0f;
    }
    out.fraction = fraction;
    out.speedClosedMps = vClosed;
    out.speedOpenMps = vOpen;
    out.level = fraction < 0.0f ? 0.0f : (fraction > 1.0f ? 1.0f : fraction);
    if (fraction <= 0.0f) {
        out.status = CurveStatus::BelowClosed;
    } else if (fraction >= 1.0f) {
        out.status = CurveStatus::AboveOpen;
    } else {
        out.status = CurveStatus::Inside;
    }
    return out;
}

}  // namespace airbrake
