extern "C" {
#include "TDJTransport.h"
}
#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <ctime>
#include <fstream>
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <mach/thread_policy.h>
#include <pthread.h>
#include <thread>
#include <vector>
using Clock = std::chrono::steady_clock;

static uint64_t render_thread_cpu_nanoseconds() {
    timespec value{};
    if (clock_gettime(CLOCK_THREAD_CPUTIME_ID, &value) != 0)
        std::abort();
    return uint64_t(value.tv_sec) * 1'000'000'000 + uint64_t(value.tv_nsec);
}
static uint32_t enable_callback_schedule(double periodSeconds) {
    mach_timebase_info_data_t clock{};
    if (mach_timebase_info(&clock) != KERN_SUCCESS || clock.numer == 0)
        return 0;
    const auto ticks = [clock](double seconds) {
        return static_cast<uint32_t>(std::llround(seconds * 1e9 * clock.denom / clock.numer));
    };
    const uint32_t period = ticks(periodSeconds);
    thread_time_constraint_policy_data_t policy{period, ticks(periodSeconds * 0.975), period, 1};
    const auto thread = pthread_mach_thread_np(pthread_self());
    const auto status = thread_policy_set(thread, THREAD_TIME_CONSTRAINT_POLICY,
        reinterpret_cast<thread_policy_t>(&policy), THREAD_TIME_CONSTRAINT_POLICY_COUNT);
    if (status != KERN_SUCCESS)
        std::fprintf(stderr, "Could not set the render thread policy (%d).\n", status);
    return status == KERN_SUCCESS ? period : 0;
}

int main(int argc, char **argv) {
    if (argc != 5 && argc != 6) {
        fprintf(stderr, "Usage: performance-render-stress output.json seconds paced workers [scratch]\n");
        return 2;
    }
    const char *path = argv[1];
    double seconds = atof(argv[2]);
    bool paced = atoi(argv[3]) != 0;
    int workers = atoi(argv[4]);
    const bool scratchTraffic = argc == 6 && atoi(argv[5]) != 0;
    if (seconds <= 0 || seconds > 14400 || workers < 0 || workers > 8)
        return 2;
    const double rate = 48000;
    const unsigned block = 128;
    std::vector<float> samples(48000 * 12 * 2);
    for (size_t frame = 0; frame < samples.size() / 2; frame++) {
        double t = double(frame) / rate;
        float value =
            float(0.03 * sin(t * 2 * M_PI * 173) + 0.02 * sin(t * 2 * M_PI * 791) + 0.01 * sin(t * 2 * M_PI * 2221));
        samples[2 * frame] = value;
        samples[2 * frame + 1] = -value;
    }
    tdj_asset *asset = tdj_asset_create(samples.data(), samples.size() / 2, rate);
    tdj_engine *engine = tdj_engine_create(rate, 0.5);
    if (!asset || !engine)
        return 3;
    uint64_t commandID = 0;
    unsigned rejected = 0, invalidAudio = 0, clockErrors = 0, queueFull = 0;
    auto send = [&](int kind, int deck, int flag, double value = 0, double value2 = 0, double value3 = 0,
                    double touchRate = 1) {
        tdj_command c{};
        c.kind = kind;
        c.deck = deck;
        c.flag = flag;
        c.id = ++commandID;
        c.generation = deck + 1;
        c.value = value;
        c.value2 = value2;
        c.value3 = value3;
        c.touch_rate = touchRate;
        if (kind == TDJ_LOAD)
            c.asset = asset;
        if (!tdj_submit(engine, c))
            queueFull++;
    };
    auto drain = [&] {
        tdj_message message{};
        while (tdj_read_message(engine, &message))
            if (message.status != TDJ_OK && message.status != TDJ_RETIRED)
                rejected++;
    };
    for (int deck = 0; deck < 2; deck++) {
        send(TDJ_LOAD, deck, 9, 0, 120, 0);
        send(TDJ_LOOP, deck, 1, 48000, 240000);
    }
    send(TDJ_TEMPO, 0, 0, 132);
    send(TDJ_PLAY, 0, 0);
    send(TDJ_PLAY, 1, 0);
    tdj_render(engine, 0, nullptr, nullptr);
    drain();
    std::atomic<bool> stop{false};
    std::atomic<uint64_t> work{0};
    std::vector<std::thread> load;
    for (int w = 0; w < workers; w++)
        load.emplace_back([&] {
            std::vector<double> data(2 * 1024 * 1024, 0.1);
            while (!stop.load(std::memory_order_relaxed)) {
                for (size_t i = 1; i < data.size(); i++)
                    data[i] = fmod(data[i] + data[i - 1] * 1.00000001, 1.0);
                work.fetch_add(1, std::memory_order_relaxed);
            }
        });
    unsigned long blocks = (unsigned long)ceil(seconds * rate / block);
    std::vector<double> timings;
    timings.reserve(blocks);
    float left[block], right[block], cueL[block], cueR[block];
    const uint32_t callbackPeriod = paced ? enable_callback_schedule(block / rate) : 0;
    if (paced && !callbackPeriod) {
        stop.store(true);
        for (auto &thread : load)
            thread.join();
        tdj_engine_destroy(engine);
        tdj_asset_destroy(asset);
        return 4;
    }
    const uint64_t callbackStart = mach_absolute_time();
    auto started = Clock::now();
    unsigned overruns = 0;
    unsigned cpuOverruns = 0;
    double maximumCPU = 0;
    double maximumElapsed = 0;
    double cpuAtMaximumElapsed = 0;
    double peak = 0;
    for (unsigned long n = 0; n < blocks; n++) {
        tdj_snapshot state{};
        tdj_read_snapshot(engine, &state);
        if (n % 6 == 0) {
            double x = 0.5 + 0.49 * sin(n * 0.019);
            send(TDJ_TEMPO, 0, 0, 120 + 35 * sin(n * 0.003));
            for (int deck = 0; deck < 2; deck++) {
                send(TDJ_MIXER, deck, TDJ_MIX_FILTER_X, 2 * x - 1);
                send(TDJ_MIXER, deck, TDJ_MIX_FILTER_Y, 0.95);
                send(TDJ_MIXER, deck, TDJ_MIX_FILTER_ENABLED, 1);
                for (int slot = 0; slot < 3; slot++)
                    send(TDJ_FX, deck, (((n / 600 + slot) % TDJ_EFFECT_COUNT) | (slot << 8)), x, 0.5, 1);
                const auto &d = deck == 0 ? state.a : state.b;
                if (n % 60 == 0 && d.state == TDJ_PLAYING)
                    send(TDJ_LOOP, deck, 1, 48000 + (n / 60 % 4) * 12000, 240000 + (n / 60 % 4) * 12000);
            }
        }
        if (scratchTraffic && n % 6 == 0) {
            static const double rates[] = {-2, -.25, 1, .25, 2};
            for (int deck = 0; deck < 2; deck++) {
                const auto &d = deck == 0 ? state.a : state.b;
                if (d.state != TDJ_PLAYING)
                    continue;
                if ((n / 6) % 24 == 23)
                    send(TDJ_TOUCH, deck, 0);
                else
                    send(TDJ_TOUCH, deck, TDJ_TOUCH_WITH_RATE, d.source_frame, 0, 0, rates[(n / 6) % 5]);
            }
        }
        auto before = Clock::now();
        const uint64_t cpuBefore = render_thread_cpu_nanoseconds();
        if (!tdj_render_buses(engine, block, left, right, cueL, cueR))
            clockErrors++;
        const double cpu = (render_thread_cpu_nanoseconds() - cpuBefore) * 1e-9;
        double elapsed = std::chrono::duration<double>(Clock::now() - before).count();
        maximumCPU = std::max(maximumCPU, cpu);
        if (elapsed > maximumElapsed) {
            maximumElapsed = elapsed;
            cpuAtMaximumElapsed = cpu;
        }
        if (cpu > block / rate)
            cpuOverruns++;
        timings.push_back(elapsed);
        if (elapsed > block / rate)
            overruns++;
        drain();
        tdj_read_snapshot(engine, &state);
        if (state.output_frame != (n + 1) * block)
            clockErrors++;
        for (unsigned f = 0; f < block; f++) {
            if (!std::isfinite(left[f]) || !std::isfinite(right[f]))
                invalidAudio++;
            peak = std::max(peak, std::max(std::abs(double(left[f])), std::abs(double(right[f]))));
        }
        if (paced && mach_wait_until(callbackStart + (n + 1) * uint64_t(callbackPeriod)) != KERN_SUCCESS)
            clockErrors++;
    }
    double wall = std::chrono::duration<double>(Clock::now() - started).count();
    if (paced) {
        thread_standard_policy_data_t standard{};
        const auto thread = pthread_mach_thread_np(pthread_self());
        if (thread_policy_set(thread, THREAD_STANDARD_POLICY, reinterpret_cast<thread_policy_t>(&standard),
                              THREAD_STANDARD_POLICY_COUNT) != KERN_SUCCESS)
            clockErrors++;
    }
    stop.store(true);
    for (auto &thread : load)
        thread.join();
    std::sort(timings.begin(), timings.end());
    bool passed = !rejected && !invalidAudio && !clockErrors && !queueFull && !overruns;
    std::ofstream output(path);
    output.precision(12);
    output << "{\n\"scope\":\"C renderer; two keylocked looping decks, six FX, rapid controls and optional "
              "scratch/release traffic; not hardware or iPad UI\",\n";
    output << "\"passed\":" << (passed ? "true" : "false") << ",\n\"paced\":" << (paced ? "true" : "false")
           << ",\n\"renderThreadPolicy\":\"" << (paced ? "mach-time-constraint" : "standard") << "\""
           << ",\n\"workers\":" << workers << ",\n\"workerPasses\":" << work.load() << ",\n";
    output << "\"scratchTraffic\":" << (scratchTraffic ? "true" : "false") << ",\n";
    output << "\"musicalSeconds\":" << blocks * block / rate << ",\n\"wallSeconds\":" << wall
           << ",\n\"blocks\":" << blocks << ",\n\"commands\":" << commandID << ",\n";
    output << "\"effectCatalogCount\":" << TDJ_EFFECT_COUNT
           << ",\n\"bufferFrames\":128,\n\"sampleRate\":48000,\n\"deadlineMilliseconds\":" << block / rate * 1000
           << ",\n";
    output << "\"p50Milliseconds\":" << timings[timings.size() / 2] * 1000
           << ",\n\"p99Milliseconds\":" << timings[(timings.size() - 1) * 99 / 100] * 1000 << ",\n";
    output << "\"maxMilliseconds\":" << timings.back() * 1000 << ",\n\"deadlineOverruns\":" << overruns
           << ",\n\"threadCPUDeadlineOverruns\":" << cpuOverruns
           << ",\n\"maxThreadCPUMilliseconds\":" << maximumCPU * 1000
           << ",\n\"threadCPUAtMaxWallMilliseconds\":" << cpuAtMaximumElapsed * 1000
           << ",\n\"rejectedCommands\":" << rejected << ",\n\"queueFull\":" << queueFull
           << ",\n\"invalidAudioSamples\":" << invalidAudio << ",\n\"clockErrors\":" << clockErrors
           << ",\n\"peak\":" << peak << "\n}\n";
    output.close();
    bool saved = bool(output);
    tdj_engine_destroy(engine);
    tdj_asset_destroy(asset);
    return !saved ? 4 : passed ? 0 : 1;
}
