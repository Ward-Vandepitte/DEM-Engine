//  Copyright (c) 2026, virtual-proctor livelock investigation (DEM-Engine issue #71)
//  Env-gated host-side tracing of the kT/dT synchronization protocol, to classify the
//  mid-run livelock wedge locus (single-CD-pass hang vs repeated-CD vs handshake wedge).
//  Zero overhead when DEME_WEDGE_TRACE is unset (one static getenv + branch per site).
//  BSD-3, same licence as DEM-Engine.

#ifndef DEME_WEDGE_TRACE_H
#define DEME_WEDGE_TRACE_H

#include <chrono>
#include <cstdio>
#include <cstdlib>

namespace deme {
inline bool wedgeTraceOn() {
    static const bool on = (std::getenv("DEME_WEDGE_TRACE") != nullptr);
    return on;
}
inline double wedgeNowS() {
    using namespace std::chrono;
    return duration<double>(steady_clock::now().time_since_epoch()).count();
}
}  // namespace deme

#define DEME_WEDGE_TRACE(...)                                       \
    do {                                                            \
        if (deme::wedgeTraceOn()) {                                 \
            std::fprintf(stderr, "WEDGE %.4f ", deme::wedgeNowS()); \
            std::fprintf(stderr, __VA_ARGS__);                      \
            std::fprintf(stderr, "\n");                             \
            std::fflush(stderr);                                    \
        }                                                           \
    } while (0)

#endif
