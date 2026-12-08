#ifndef TDJ_LOFI_H
#define TDJ_LOFI_H
#include <float.h>
#include <stdint.h>
#include <string.h>

// Digital LoFi type 8 coefficient curves at 44.1 kHz.
static const float lofi_clock_hz[128] = {
    44100.0f, 42034.6992f, 40066.8008f, 38191.3008f, 36403.3008f, 34698.0f, 33070.3984f, 31515.5996f,
    30040.1992f, 28634.6992f, 27293.8008f, 26015.0f, 24795.8008f, 23633.6992f, 22526.4004f, 21471.1992f,
    20465.9004f, 19507.8008f, 18594.6992f, 17723.9004f, 16893.0996f, 16099.7998f, 15343.7998f, 14626.4004f,
    13941.7002f, 13288.5996f, 12665.9004f, 12072.2998f, 11506.5f, 10967.5f, 10453.9004f, 9964.46973f,
    9498.04004f, 9053.37012f, 8629.21973f, 8224.36035f, 7837.56982f, 7470.93018f, 7121.37012f, 6787.85986f,
    6469.81006f, 6166.58984f, 5877.58984f, 5602.20996f, 5339.81006f, 5089.79004f, 4851.54004f, 4624.43018f,
    4407.85986f, 4201.20996f, 4003.86011f, 3816.0f, 3637.54004f, 3467.23999f, 3304.81006f, 3149.93994f,
    3002.31006f, 2861.62012f, 2727.57007f, 2599.84009f, 2478.12988f, 2362.12988f, 2251.54004f, 2146.04004f,
    2045.32996f, 1949.10999f, 1858.01001f, 1771.06006f, 1688.10999f, 1609.01001f, 1533.59998f, 1461.72998f,
    1393.23999f, 1327.98999f, 1265.81006f, 1206.56006f, 1150.07996f, 1096.20996f, 1044.81006f, 995.721008f,
    949.033997f, 904.64502f, 862.289001f, 821.892029f, 783.374023f, 746.659973f, 711.672974f, 678.335022f,
    646.570984f, 616.302979f, 587.453979f, 559.947998f, 533.708984f, 508.65799f, 484.742004f, 462.082001f,
    440.455994f, 419.825989f, 400.153015f, 381.398987f, 363.524994f, 346.493988f, 330.265991f, 314.803009f,
    300.067993f, 286.020996f, 272.622986f, 259.838013f, 247.625f, 236.022995f, 224.981995f, 214.447998f,
    204.401001f, 194.820999f, 185.690994f, 176.990005f, 168.699005f, 160.800003f, 153.272003f, 146.098007f,
    139.257004f, 132.729996f, 126.499001f, 120.555f, 114.918999f, 109.540001f, 104.408997f, 99.5159988f,
};

static const float lofi_quantizer_gain[128] = {
    0.999929011f, 0.99988699f, 0.999844015f, 0.999830008f, 0.999816f, 0.99980402f, 0.999783993f, 0.999768972f,
    0.999745011f, 0.999723971f, 0.999706984f, 0.999683976f, 0.999657989f, 0.999632001f, 0.99960202f, 0.999571979f,
    0.999541998f, 0.999508977f, 0.999472022f, 0.999432981f, 0.999399006f, 0.999356985f, 0.99931401f, 0.999266028f,
    0.999215007f, 0.999158978f, 0.999107003f, 0.999046981f, 0.998986006f, 0.998923004f, 0.998849988f, 0.998776972f,
    0.998700976f, 0.998620987f, 0.998521984f, 0.998431027f, 0.99830699f, 0.998188972f, 0.998081982f, 0.997959018f,
    0.997856975f, 0.997739017f, 0.997613013f, 0.997493982f, 0.997340977f, 0.997187972f, 0.996991992f, 0.996752977f,
    0.996532977f, 0.996282995f, 0.996051013f, 0.995805025f, 0.995514989f, 0.995212018f, 0.994895995f, 0.994548976f,
    0.994193017f, 0.993821979f, 0.993404984f, 0.992949009f, 0.992478013f, 0.991962016f, 0.99148798f, 0.991032004f,
    0.99051398f, 0.989983022f, 0.989362001f, 0.988672018f, 0.987987995f, 0.987245023f, 0.98615098f, 0.98327899f,
    0.980063021f, 0.976604998f, 0.972775996f, 0.968585014f, 0.964115024f, 0.959115028f, 0.953746021f, 0.947975993f,
    0.941635013f, 0.935064971f, 0.928043008f, 0.920437992f, 0.912231982f, 0.903189003f, 0.89330399f, 0.882660985f,
    0.871559024f, 0.859857976f, 0.847970009f, 0.83583498f, 0.823022008f, 0.80943501f, 0.794954002f, 0.779681027f,
    0.763969004f, 0.747906983f, 0.731601f, 0.71487999f, 0.697835982f, 0.680395007f, 0.662804008f, 0.644931018f,
    0.626320004f, 0.607442975f, 0.588144004f, 0.568693995f, 0.549628973f, 0.530731022f, 0.511729002f, 0.492688f,
    0.473282993f, 0.453761011f, 0.434260011f, 0.414631009f, 0.395042002f, 0.375391006f, 0.355762988f, 0.336380005f,
    0.317203999f, 0.298718989f, 0.285863996f, 0.273034006f, 0.260235012f, 0.247463003f, 0.234881997f, 0.222488999f,
};

typedef struct {
    double rate, clock, clock_step, gain_step;
    effect_gain_slew dry, wet;
    float x, y, target_x, target_y, prepared_x, pole;
    float held[2], previous_input[2], previous_code[2], follower, dither;
    float scale, inverse, quarter_step, quantizer_gain;
    uint32_t noise;
    unsigned clock_index[2], block_remaining;
    bool enabled, touch_down, initialized, hold, quantize, x_pending, silent[2];
} digital_lofi_state;

static void lofi_clear_history(digital_lofi_state *v) {
    memset(v->held, 0, sizeof(v->held));
    memset(v->previous_code, 0, sizeof(v->previous_code));
    memset(v->previous_input, 0, sizeof(v->previous_input));
    v->follower = v->dither = 0;
    v->silent[0] = v->silent[1] = true;
}

static void lofi_reset(digital_lofi_state *v, double rate) {
    *v = (digital_lofi_state){0};
    v->rate = rate;
    v->gain_step = fmin(32768, 128 * 44100 / rate);
    v->pole = rate == 44100 ? 0.99f : powf(0.99f, (float)(44100 / rate));
    v->dry = (effect_gain_slew){32767, 32767, false};
    v->x = 0.5f;
    v->prepared_x = -1;
    lofi_clear_history(v);
}

static float lofi_lookup(const float *table, float index) {
#pragma clang fp contract(off)
    if (index < 0 || index >= 127)
        return table[127];
    unsigned lower = (unsigned)index;
    return table[lower] + (table[lower + 1] - table[lower]) * (index - lower);
}

static void lofi_prepare(digital_lofi_state *v) {
#pragma clang fp contract(off)
    if (v->prepared_x == v->x)
        return;
    v->prepared_x = v->x;
    float clock_shape = 1.0f - (1.805f * v->x) * v->x;
    float depth_shape = v->x * 0.8f;
    v->hold = clock_shape * 1024.0f >= 0.5f;
    v->quantize = depth_shape * 1024.0f >= 0.5f;
    v->clock_step = (1.0 / v->rate) * lofi_lookup(lofi_clock_hz, clock_shape * 127.0f);
    float exponent = (12.0f - 11.0f * depth_shape) - 1.0f;
    int whole = (int)(exponent + 0.5f);
    float fraction = exponent - whole;
    // Construct the exact power-of-two scale. X limits whole to the range 0 through 11.
    uint32_t scale_bits = (127u + (unsigned)whole) << 23;
    float scale;
    memcpy(&scale, &scale_bits, sizeof(scale));
    v->scale = scale * (1.0f + fraction * (0.708f + fraction * 0.248f));
    v->inverse = 1.0f / v->scale;
    v->quarter_step = 0.25f * v->inverse;
    v->quantizer_gain = lofi_lookup(lofi_quantizer_gain, depth_shape * 127.0f);
}

static void lofi_hold(digital_lofi_state *v, float samples[2]) {
    float half_cycle = (float)v->clock + 0.5f;
    unsigned index[2] = {(unsigned)half_cycle, (unsigned)(half_cycle + 0.5f)};
    for (int channel = 0; channel < 2; channel++) {
        if (index[channel] == v->clock_index[channel])
            samples[channel] = v->held[channel];
        else {
            v->clock_index[channel] = index[channel];
            v->held[channel] = samples[channel];
        }
    }
    v->clock += v->clock_step;
    if (v->clock >= 4194304) {
        // Bound the counter so single-precision rounding can still resolve the stereo offset.
        v->clock -= 4194304;
        for (int channel = 0; channel < 2; channel++)
            v->clock_index[channel] = v->clock_index[channel] >= 4194304 ? v->clock_index[channel] - 4194304 : UINT32_MAX;
    }
}

static void lofi_update_hold(digital_lofi_state *v) {
#pragma clang fp contract(off)
    if (v->hold) {
        // When X changes, the pad advances the clock once using the previous quantizer codes.
        float noise = v->quarter_step * v->dither;
        float samples[2] = {
            v->silent[0] ? v->previous_code[0] : (v->previous_code[0] + noise) * v->quantizer_gain,
            v->silent[1] ? 0 : (v->previous_code[1] - noise) * v->quantizer_gain,
        };
        lofi_hold(v, samples);
    }
}

static void lofi_quantize(digital_lofi_state *v, float scale, float inverse, float quarter_step,
                          const float input[2], float samples[2]) {
#pragma clang fp contract(off)
    float peak = fmaxf(fabsf(input[0]), fabsf(input[1]));
    float noise_rate = peak > v->follower ? 0.04127633571624756f : 0.003921389579772949f;
    v->follower += noise_rate * (peak - v->follower + 1e-18f);
    v->noise = 1103515245u * v->noise + 12345u;
    int32_t signed_noise;
    memcpy(&signed_noise, &v->noise, sizeof(signed_noise));
    v->dither = ((float)signed_noise * 4.6567e-10f) * v->follower;
    float noise = v->dither * quarter_step;
    for (int channel = 0; channel < 2; channel++) {
        float code = input[channel] * scale + 0.5f;
        float offset = code >= 0 ? 0.5f : -0.5f;
        float bin = ((float)(int)(code + offset) - 0.5f) * inverse;
        float detector = input[channel] * 63094.2109375f;
        v->silent[channel] = (int)(detector + (detector >= 0 ? 0.5f : -0.5f)) == 0;
        v->previous_code[channel] = peak == 0 ? 0 : bin;
        float quiet_code = channel == 0 && peak != 0 ? quarter_step : 0;
        float shaped_code = (bin + (channel == 0 ? noise : -noise)) * v->quantizer_gain;
        samples[channel] = v->silent[channel] ? quiet_code : shaped_code;
    }
}

static void lofi_touch(digital_lofi_state *v) {
    if (!v->initialized) {
        v->clock = 1;
        v->clock_index[1] = 1;
        v->initialized = true;
        v->noise = 12345;
    } else {
        lofi_prepare(v);
        lofi_update_hold(v);
        // The pad re-primes its quantizer with the most recent input before X starts to move.
        float samples[2] = {v->previous_input[0], v->previous_input[1]};
        v->noise = 0;
        v->follower = 0;
        lofi_quantize(v, 2048, 1.0f / 2048, 1.0f / 8192, v->previous_input, samples);
        if (v->hold) {
            double step = v->clock_step;
            v->clock_step = 44100 / v->rate;
            lofi_hold(v, samples);
            v->clock_step = step;
        }
    }
    v->x_pending = true;
}

static void lofi_begin_block(digital_lofi_state *v, bool enabled, float x, float y, unsigned frames) {
    bool touch_down = enabled && !v->enabled;
    if (!v->initialized || v->target_x != x || v->target_y != y || touch_down) {
        lofi_touch(v);
        v->target_x = x;
        v->target_y = y;
    }
    fx_gain_target(&v->dry, enabled ? 0 : 1);
    fx_gain_target(&v->wet, enabled ? 1 : 0);
    v->touch_down = enabled && (v->touch_down || touch_down);
    v->enabled = enabled;
    v->block_remaining = frames;
}

static bool lofi_has_mix(const digital_lofi_state *v) {
    return v->enabled || v->wet.level > 0 || v->dry.moving;
}

static float lofi_slew(float value, float target, float pole) {
#pragma clang fp contract(off)
    float next = (1.0f - pole) * target + pole * value;
    return next < FLT_MIN ? 0 : next;
}

static void lofi_process(digital_lofi_state *v, double *l, double *r) {
#pragma clang fp contract(off)
    if (!v->block_remaining || !lofi_has_mix(v))
        return;
    if (v->touch_down) {
        // Keep dry silence silent when a touch arrives after the source has stopped.
        if (*l == 0 && *r == 0)
            lofi_clear_history(v);
        v->touch_down = false;
    }
    float input[2] = {(float)*l, (float)*r};
    float samples[2] = {input[0], input[1]};
    float amount = v->y;
    lofi_prepare(v);
    if (v->x_pending) {
        lofi_update_hold(v);
        v->x_pending = v->x != v->target_x;
        if (v->x_pending)
            v->x = lofi_slew(v->x, v->target_x, v->pole);
    }
    if (v->y != v->target_y)
        v->y = lofi_slew(v->y, v->target_y, v->pole);
    if (v->quantize)
        lofi_quantize(v, v->scale, v->inverse, v->quarter_step, input, samples);
    memcpy(v->previous_input, input, sizeof(input));
    if (v->hold)
        lofi_hold(v, samples);
    float wet_l = input[0] + (samples[0] - input[0]) * amount;
    float wet_r = input[1] + (samples[1] - input[1]) * amount;
    bool block_end = --v->block_remaining == 0;
    if (!v->dry.moving && !v->wet.moving) {
        *l = wet_l;
        *r = wet_r;
        return;
    }
    double dry = fx_gain_next(&v->dry, v->gain_step, block_end);
    double wet = fx_gain_next(&v->wet, v->gain_step, block_end);
    *l = *l * dry + wet_l * wet;
    *r = *r * dry + wet_r * wet;
}

#endif
