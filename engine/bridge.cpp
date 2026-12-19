// GPL-3.0. Called only by the Stockfish worker isolate.
#include <memory>
#include <mutex>
#include "src/bitboard.h"
#include "src/position.h"
#include "src/tune.h"
#include "src/uci.h"

using namespace Stockfish;

extern "C" __attribute__((visibility("default")))
const char* trainer_uci(const char* commands) {
    static std::mutex mutex;
    std::lock_guard<std::mutex> lock(mutex);
    static auto engine = [] {
        Bitboards::init();
        Position::init();
        static char name[] = "stockfish";
        static char* argv[] = {name, nullptr};
        auto uci = std::make_unique<UCIEngine>(1, argv);
        Tune::init(uci->engine_options());
        return uci;
    }();
    // The Dart caller copies the result immediately, before the next call.
    static thread_local std::string result;
    result = engine->run_batch(commands);
    return result.c_str();
}
