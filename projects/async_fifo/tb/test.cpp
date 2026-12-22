#include "Vasync_fifo.h"
#include "verilated_vcd_c.h"
#include <cstdint>
#include <string>
#include <deque>
#include <iostream>
#include <random>
#include <stdexcept>

// One scheduler drives both clocks. Sample both interfaces before either NBA.
static void exercise(unsigned seed, int wh, int rh, int phase, bool waves) {
    VerilatedContext context;
    context.traceEverOn(waves);
    Vasync_fifo d{&context};
    VerilatedVcdC trace;
    if (waves) {
        d.trace(&trace, 8);
        const std::string name = "fifo_" + std::to_string(wh) + "_" + std::to_string(rh) + ".vcd";
        trace.open(name.c_str());
    }
    std::mt19937 rng(seed);
    std::deque<uint32_t> expected;
    unsigned writes = 0, reads = 0, flushed = 0, full = 0, empty = 0, simultaneous = 0;
    d.wclk = d.rclk = d.wvalid = d.rready = 0;
    d.rst_n = 1;
    d.eval();
    for (int t = 0; t < 42000; ++t) {
        auto check = [&](bool ok, const char* reason) {
            if (!ok) {
                std::cerr << "seed=" << seed << " half periods=" << wh << "," << rh
                          << " phase=" << phase << " t=" << t << " depth=" << expected.size() << "\n";
                if (waves) trace.close();
                throw std::runtime_error(reason);
            }
        };
        // Reset during a forced fill. Abort any unaccepted source beat.
        d.rst_n = t >= 33 && (t < 20003 || t >= 20044);
        if (!d.rst_n) {
            flushed += expected.size();
            expected.clear();
            d.wvalid = d.rready = 0;
        }
        const bool wc = t % wh == 0;
        const bool rc = t >= phase && (t - phase) % rh == 0;
        const bool fill = t < 800 || (t >= 19200 && t < 20003);
        const bool drain = (t >= 800 && t < 1600) || t >= 40000;
        if (d.rst_n && wc && d.wclk && !d.wvalid) {
            d.wvalid = !drain && (fill || rng() % 4 != 0);
            d.wdata = rng();
        }
        if (d.rst_n && rc && d.rclk)
            d.rready = !fill && (drain || rng() % 3 != 0);
        d.eval();
        if (!d.rst_n) check(!d.wready && !d.rvalid, "reset failed");
        const bool we = wc && !d.wclk && d.wvalid;
        const bool re = rc && !d.rclk && d.rready;
        const bool push = we && d.wready;
        const bool pop = re && d.rvalid;
        full += we && !d.wready && expected.size() == 16;
        empty += re && !d.rvalid && expected.empty();
        simultaneous += push && pop;
        if (push) check(expected.size() < 16, "overflow");
        if (pop) {
            check(!expected.empty(), "underflow");
            check(d.rdata == expected.front(), "ordering/data error");
            expected.pop_front();
            ++reads;
        }
        if (push) {
            expected.push_back(d.wdata);
            ++writes;
        }
        if (wc) d.wclk ^= 1;
        if (rc) d.rclk ^= 1;
        d.eval();
        if (waves) trace.dump(t);
        if (push) d.wvalid = 0;
    }
    if (waves) trace.close();
    d.final();
    if (!expected.empty() || writes != reads + flushed || flushed != 16 ||
        !full || !empty || reads < 256 || (phase == 0 && !simultaneous))
        throw std::runtime_error("FIFO drain or coverage failure");
    std::cout << "PASS async_fifo seed=" << seed << " half periods=" << wh << "," << rh
              << " phase=" << phase << " reads=" << reads << " flushed=" << flushed
              << " simultaneous=" << simultaneous << "\n";
}

int main(int argc, char** argv) {
    const unsigned seed = argc > 1 ? std::stoul(argv[1]) : 1;
    const bool waves = argc > 2 && std::string(argv[2]) == "+waves";
    exercise(seed, 2, 7, 1, waves);
    exercise(seed, 7, 2, 1, waves);
    exercise(seed, 3, 5, 0, waves);
    exercise(seed, 4, 4, 0, waves);
}
