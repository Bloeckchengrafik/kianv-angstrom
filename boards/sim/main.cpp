#include "Vsim_top.h"
#include "verilated.h"
#include "profile.h"

#include <cstdint>
#include <cstdio>

int main(int argc, char** argv) {
    VerilatedContext ctx;
    ctx.commandArgs(argc, argv);

    Vsim_top top{&ctx};

    auto tick = [&]() {
        top.clk_i = 0;
        top.eval();
        ctx.timeInc(1);

        top.clk_i = 1;
        top.eval();
        ctx.timeInc(1);
    };

    constexpr int sample_hz = KIANV_BOARD_UART_BAUD * 8;
    constexpr int sample_div = (KIANV_BOARD_CLK_HZ + sample_hz / 2) / sample_hz;
    constexpr int bit_cycles = sample_div * 8;

    int remaining = 0;
    int bit = 0;
    uint8_t data = 0;
    bool receiving = false;
    bool previous_tx = true;

    while (!ctx.gotFinish() && !top.halted_o) {
        tick();

        if (top.reboot_req_o) {
            receiving = false;
            previous_tx = true;
            continue;
        }

        bool tx = top.tx_o;

        if (!receiving) {
            if (previous_tx && !tx) {
                receiving = true;
                remaining = bit_cycles + bit_cycles / 2;
                bit = 0;
                data = 0;
            }
        } else if (--remaining == 0) {
            if (bit < 8) {
                data |= uint8_t(tx) << bit++;
                remaining = bit_cycles;
            } else {
                if (tx) {
                    std::putchar(data);
                    std::fflush(stdout);
                }

                receiving = false;
            }
        }

        previous_tx = tx;
    }

    top.final();
}
