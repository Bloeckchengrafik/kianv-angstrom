#include "Vsim_top.h"
#include "verilated.h"
#include "profile.h"

#include <cstdint>
#include <cstdio>
#include <iostream>
#include <poll.h>
#include <queue>
#include <unistd.h>
#include <optional>

#include <termios.h>
#include <unistd.h>

class RawTerminal {
    termios original{};
    bool active = false;

public:
    RawTerminal() {
        if (tcgetattr(STDIN_FILENO, &original) != 0)
            return;

        termios raw = original;
        cfmakeraw(&raw);
        raw.c_oflag |= OPOST | ONLCR;

        active = tcsetattr(
            STDIN_FILENO, TCSANOW, &raw
        ) == 0;
    }

    ~RawTerminal() {
        if (active)
            tcsetattr(STDIN_FILENO, TCSANOW, &original);
    }

    RawTerminal(const RawTerminal&) = delete;
    RawTerminal& operator=(const RawTerminal&) = delete;
};

std::optional<uint8_t> read_async() {
    pollfd pfd{STDIN_FILENO, POLLIN, 0};

    if (poll(&pfd, 1, 0) > 0 && (pfd.revents & POLLIN)) {
        uint8_t byte;

        if (read(STDIN_FILENO, &byte, 1) == 1)
            return byte;
    }

    return std::nullopt;
}

int main(int argc, char** argv) {
    RawTerminal terminal;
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
    int rxPollCounter = 0;
    uint16_t rxFrame = 0;
    int rxBits = 0;
    int rxCycles = 0;
    std::queue<uint8_t> keystrokes;
    std::cout << "[+] Starting KianV-Ångstöm in Verilator. Use Ctrl+x to exit" << std::endl;

    while (!ctx.gotFinish() && !top.halted_o) {
        if (rxCycles == 0) {
            if (rxBits == 0 && !keystrokes.empty()) {
                uint8_t byte = keystrokes.front();
                keystrokes.pop();
                rxFrame = (1u << 9) | (uint16_t(byte) << 1);
                rxBits = 10;
            }

            if (rxBits > 0) {
                top.rx_i = rxFrame & 1;
                rxFrame >>= 1;
                rxBits--;
                rxCycles = bit_cycles;
            } else {
                top.rx_i = 1;
            }
        }

        if (rxCycles > 0)
            rxCycles--;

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

        if (rxPollCounter++ > 4096) {
            rxPollCounter = 0;
            if (auto byte = read_async()) {
                if (*byte == 0x18) break; // use ctrl+x for exit
                keystrokes.push(*byte);
            }
        }
    }

    top.final();
}
