// Self-test of the mode 5 airbrake law against MATLAB (review item CTL-04).
//
// Checks the generated tables (airbrake/reference_curves.hpp) and the
// algorithm (airbrake/curve_command.hpp):
//  - the stored CRC-32 matches the tables (flash integrity);
//  - every test case written by rocketAirbrakeExportCurves.m gives the same
//    level (within kCurveTestTolerance) and status as MATLAB;
//  - non-finite inputs command the brakes closed;
//  - curvesValid rejects bad tables at compile time.
// Build (from Navigation/cpp):
//   g++ -std=c++17 -Wall -Wextra -Werror -O2 -Iinclude tests/test_reference_curves.cpp -o build/test_reference_curves
// Exit code 0 when everything passes.
#include <cmath>
#include <cstdio>
#include <limits>

#include "airbrake/reference_curves.hpp"

namespace {

using airbrake::CurveStatus;
using airbrake::CurveTable;
using airbrake::curvesValid;

// Compile-time checks of curvesValid on small hand-made tables.
constexpr CurveTable<3> kGood{100.0f, 0.0f, {{50.0f, 20.0f, 0.0f}}, {{60.0f, 30.0f, 0.0f}}, 0u};
constexpr CurveTable<3> kOpenBelowClosed{100.0f, 0.0f, {{50.0f, 20.0f, 0.0f}}, {{40.0f, 30.0f, 0.0f}}, 0u};
constexpr CurveTable<3> kNotZeroAtTarget{100.0f, 0.0f, {{50.0f, 20.0f, 1.0f}}, {{60.0f, 30.0f, 1.0f}}, 0u};
constexpr CurveTable<3> kNegativeSpeed{100.0f, 0.0f, {{50.0f, -1.0f, 0.0f}}, {{60.0f, 30.0f, 0.0f}}, 0u};
constexpr CurveTable<3> kBadTarget{0.0f, 0.0f, {{50.0f, 20.0f, 0.0f}}, {{60.0f, 30.0f, 0.0f}}, 0u};
static_assert(curvesValid(kGood));
static_assert(!curvesValid(kOpenBelowClosed));
static_assert(!curvesValid(kNotZeroAtTarget));
static_assert(!curvesValid(kNegativeSpeed));
static_assert(!curvesValid(kBadTarget));

}  // namespace

int main() {
    namespace gen = airbrake::generated;
    const auto& table = gen::kReferenceCurves;
    int failures = 0;

    const std::uint32_t crc = airbrake::tableCrc32(table);
    if (!airbrake::checksumOk(table)) {
        std::printf("FAIL checksum: computed 0x%08X, stored 0x%08X\n",
                    static_cast<unsigned>(crc), static_cast<unsigned>(table.crc32));
        ++failures;
    } else {
        std::printf("PASS checksum 0x%08X\n", static_cast<unsigned>(crc));
    }

    float worst = 0.0f;
    int mismatches = 0;
    for (const auto& c : gen::kCurveTestCases) {
        const auto r = airbrake::curveCommand(table, c.heightAglM, c.speedUpMps);
        const float diff = std::fabs(r.level - c.level);
        if (diff > worst) worst = diff;
        if (diff > gen::kCurveTestTolerance || static_cast<std::uint8_t>(r.status) != c.status) {
            ++mismatches;
            std::printf("  mismatch h=%.3f v=%.3f: level %.6f (MATLAB %.6f), status %u (MATLAB %u)\n",
                        static_cast<double>(c.heightAglM), static_cast<double>(c.speedUpMps),
                        static_cast<double>(r.level), static_cast<double>(c.level),
                        static_cast<unsigned>(r.status), static_cast<unsigned>(c.status));
        }
    }
    std::printf("%s test cases: %zu, worst level difference %.3g, mismatches %d\n",
                mismatches == 0 ? "PASS" : "FAIL", gen::kCurveTestCases.size(),
                static_cast<double>(worst), mismatches);
    failures += mismatches;

    const float nan = std::numeric_limits<float>::quiet_NaN();
    const auto a = airbrake::curveCommand(table, nan, 100.0f);
    const auto b = airbrake::curveCommand(table, 500.0f, nan);
    const bool invalidOk = a.status == CurveStatus::Invalid && a.level == 0.0f &&
                           b.status == CurveStatus::Invalid && b.level == 0.0f;
    std::printf("%s non-finite inputs command the brakes closed\n", invalidOk ? "PASS" : "FAIL");
    if (!invalidOk) ++failures;

    std::printf("%s\n", failures == 0 ? "ALL PASS" : "FAILED");
    return failures == 0 ? 0 : 1;
}
