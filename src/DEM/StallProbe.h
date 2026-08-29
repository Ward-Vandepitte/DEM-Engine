//  Copyright (c) 2026, virtual-proctor kT/dT deadlock investigation (#1716)
//  Bounded waits for the kT/dT handshake, plus a sidecar record of the handshake state at the
//  moment a wait times out.
//  BSD-3, same licence as DEM-Engine.
//
//  WHY THIS EXISTS
//  Every kT/dT condition-variable wait in this engine is unbounded, so a lost wakeup is a
//  permanent, silent hang: all threads park in futex_wait_queue, the GPU idles at 0 %, and the
//  process accumulates no CPU time. Three such wedges were observed in the #1716 CTC deck at
//  3 744 / 29 375 / 29 640 steps.
//
//  Giving each wait a deadline does two things. It makes the hang RECOVERABLE -- on timeout the
//  caller re-tests its predicate, so a notification that was lost while the waiter was not yet
//  queued on the CV is picked up on the next pass. And it makes the hang OBSERVABLE, which is the
//  point of this header: the state recorded at the timeout is what distinguishes a lost wakeup
//  (the predicate flag is ALREADY TRUE -- somebody signalled while we were not on the queue) from
//  a work order that was never sent, or from a stalled CUDA call (flag still false).
//
//  DIAGNOSTICS GO TO A SIDECAR FILE, NEVER TO stdout/stderr. The campaign watchdog
//  (virtual-proctor's retry_ctc_shear.sh) detects a wedged run by its log going silent for
//  RUN_SILENCE_S. Printing progress from a wedged run would defeat the only detector that still
//  works when a wedge produces no stall record at all -- for instance a lock-order inversion,
//  which blocks in mutex::lock() rather than in wait_for() and so never reaches this code.
//
//  Included ONLY by kT.cpp and dT.cpp. Do not include it from anything that
//  DEMCubContactDetection.cu pulls in: that translation unit costs ~137 s to rebuild, against
//  ~25 s for the two host files.

#ifndef DEME_STALL_PROBE_H
#define DEME_STALL_PROBE_H

#include <atomic>
#include <chrono>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <mutex>

namespace deme {

/// Seconds a kT/dT handshake wait may block before it re-tests its predicate and records a stall.
/// Generous by design: JIT alone is 135-170 s on this deck, and a legitimately slow kT pass must
/// never be mistaken for a wedge. Override with DEME_STALL_S.
inline unsigned stallTimeoutSeconds() {
    // Function-local static: thread-safe initialisation, and getenv is not called per wait.
    // Both worker threads reach this.
    static const unsigned secs = []() -> unsigned {
        const char* e = std::getenv("DEME_STALL_S");
        const unsigned v = (e != nullptr) ? static_cast<unsigned>(std::strtoul(e, nullptr, 10)) : 0u;
        return (v > 0u) ? v : 30u;
    }();
    return secs;
}

/// Sidecar path, or nullptr when stall recording is off. Waits stay bounded either way -- only the
/// record is optional.
inline const char* stallLogPath() {
    static const char* const path = std::getenv("DEME_STALL_LOG");
    return path;
}

/// Total handshake-wait timeouts this process has seen, across every site. A completed run with a
/// non-zero count is a run whose deadlock was RESCUED by the timeout rather than prevented -- which
/// is evidence the synchronisation fix did not hold, not evidence that it did.
inline std::atomic<std::uint64_t>& stallCount() {
    static std::atomic<std::uint64_t> n{0};
    return n;
}

/// Record one timed-out handshake wait.
///
/// THE CALLER MUST NOT HOLD THE WAITER'S MUTEX. stdio takes the FILE lock, and if the sidecar
/// write ever blocks (a full disk, or a path that is a pipe with no reader) while this thread
/// holds the mutex the notifier needs, the two threads deadlock -- manufacturing exactly the
/// failure this header exists to diagnose. Every call site unlocks, reports, then re-locks.
///
/// `produce_fresh` / `order_fresh` are the two handshake predicates. The one belonging to THIS
/// waiter is the discriminator: true at a timeout means the wakeup was lost.
inline void stallReport(const char* site,
                        std::uint64_t n_at_site,
                        int produce_fresh,
                        int order_fresh,
                        std::int64_t cur_stamp,
                        std::int64_t last_stamp,
                        std::int64_t max_drift) {
    stallCount().fetch_add(1, std::memory_order_relaxed);
    const char* path = stallLogPath();
    if (path == nullptr)
        return;

    static std::mutex io_mutex;  // two worker threads can time out at once
    std::lock_guard<std::mutex> guard(io_mutex);
    std::FILE* f = std::fopen(path, "a");
    if (f == nullptr)
        return;
    const double now = std::chrono::duration<double>(
                           std::chrono::steady_clock::now().time_since_epoch())
                           .count();
    std::fprintf(f,
                 "DEME_STALL %.4f site=%s n=%llu produce_fresh=%d order_fresh=%d "
                 "cur_stamp=%lld last_stamp=%lld max_drift=%lld timeout_s=%u\n",
                 now, site, static_cast<unsigned long long>(n_at_site), produce_fresh, order_fresh,
                 static_cast<long long>(cur_stamp), static_cast<long long>(last_stamp),
                 static_cast<long long>(max_drift), stallTimeoutSeconds());
    std::fclose(f);
}

}  // namespace deme

#endif
