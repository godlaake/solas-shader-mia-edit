#ifndef CLOUD_SHADOWS_GLSL
#define CLOUD_SHADOWS_GLSL

#include "/lib/abyss/abyssUtils.glsl"
#include "/lib/abyss/abyssClouds.glsl"

#if !defined VOXY_OPAQUE && !defined VOXY_TRANSLUCENT
uniform sampler2D cloudNoiseSampler;
uniform float cloudRain;
#endif

struct AbyssCloudLayerState {
    AbyssCloudLayer cfg;
    float horizontalScale;
    float bodyThickness;
    float verticalScale;
    float shadowHeight;
    float coverageBias;
    float coverageInvRange;
    float coverageThreshold;
    float covUvScale;
    float noiseUvScale;
    float polarScroll;
    float orbitPhase;
    float orbitWeight;
    float ringInvSpacing;
    vec2 cartDrift;
    vec2 noiseDrift;
    float verticalDrift;
};

AbyssCloudLayerState prepareAbyssCloudLayer(int cloudLayerIndex, int abyssLayer, float cloudTime) {
    AbyssCloudLayerState state;
    state.cfg = getAbyssCloudLayer(cloudLayerIndex, abyssLayer);
    state.horizontalScale = (VC_SOURCE_DEPTH / 128.0) / max(state.cfg.size, 0.1);
    state.bodyThickness = max(state.cfg.thickness * state.cfg.bodyScale, 1.0);
    state.verticalScale = VC_SOURCE_DEPTH / state.bodyThickness;
    state.shadowHeight = state.cfg.height + state.bodyThickness * 0.35;
    state.coverageBias = 0.50 - cloudRain * 0.45 - state.cfg.coverage * 0.75;
    state.coverageInvRange = 1.0 / max(1.0 - clamp(state.coverageBias, 0.0, 1.0), 1e-4);
    float shadowAttenuation = smoothstep(0.025, 1.0, 0.35);
    state.coverageThreshold = state.coverageBias + (1.0 - clamp(state.coverageBias, 0.0, 1.0)) * shadowAttenuation;
    state.noiseUvScale = state.horizontalScale * VC_SOURCE_SCALE;
    state.covUvScale = state.noiseUvScale * VC_COVERAGE_SCALE;
    state.polarScroll = cloudTime * state.cfg.speed * 0.0008333333 * state.cfg.swirlStrength;
    float windRad = radians(state.cfg.windAngle);
    state.orbitPhase = state.polarScroll * 6.2831853 + windRad + state.cfg.noiseOffset.x * 6.2831853;
    state.orbitWeight = clamp(state.cfg.swirlStrength * 0.50, 0.0, 1.0);
    state.ringInvSpacing = 1.0 / max(180.0 * max(state.cfg.size, 0.25), 1.0);
    state.cartDrift = vec2(cos(windRad), sin(windRad)) * (cloudTime * state.cfg.speed * 0.00045);
    state.noiseDrift = state.cartDrift / VC_COVERAGE_SCALE;
    state.verticalDrift = cloudTime * state.cfg.speed * 0.015;
    return state;
}

vec2 sampleAbyssCloudCoverage(vec2 relXZ, AbyssCloudLayerState layer, out float centerMask) {
    float r = length(relXZ);
    centerMask = layer.cfg.centerHoleRadius + layer.cfg.centerHoleSoftness <= 0.0
        ? 1.0
        : smoothstep(layer.cfg.centerHoleRadius, layer.cfg.centerHoleRadius + max(layer.cfg.centerHoleSoftness, 0.001), r);
    if (centerMask <= 0.0001) return vec2(0.0);

    float angle = atan(relXZ.y, relXZ.x);
    vec2 polarUv = vec2(angle * 0.159154943 - layer.polarScroll, r * layer.covUvScale * 2.4) + layer.cfg.noiseOffset;
    vec2 polarCov = textureLod(cloudNoiseSampler, polarUv, 0.0).rg;
    vec2 cartCov = textureLod(cloudNoiseSampler, relXZ * layer.covUvScale + layer.cfg.noiseOffset + layer.cartDrift, 0.0).rg;
    float polarWeight = (1.0 - smoothstep(420.0, 960.0, r)) * 0.65;
    vec2 baseCov = clamp((mix(cartCov, polarCov, polarWeight) - 0.5) * 1.28 + 0.5, 0.0, 1.0);

    float ringCoord = max(r - layer.cfg.centerHoleRadius, 0.0) * layer.ringInvSpacing + (baseCov.r - 0.5) * 0.90;
    float ringWave = 0.5 - 0.5 * cos(ringCoord * 6.2831853);
    float ringBridge = smoothstep(0.50, 0.82, baseCov.r);
    float ringFactor = mix(0.58 + 0.42 * ringWave, 1.0, ringBridge * 0.85);

    float wave1 = sin(angle - layer.orbitPhase);
    float wave2 = sin(angle * 2.0 - layer.orbitPhase * 1.37 + (baseCov.g - 0.5) * 1.6);
    float angularWave = 0.5 + 0.32 * wave1 + 0.18 * wave2;
    float orbitFactor = mix(1.0, 0.45 + 0.55 * angularWave, layer.orbitWeight);

    return baseCov * (ringFactor * orbitFactor);
}

float getAbyssLayerShadowCoverage(vec2 relXZ, AbyssCloudLayerState layer) {
    float centerMask;
    vec2 cov = sampleAbyssCloudCoverage(relXZ, layer, centerMask);
    if (centerMask <= 0.0001) return 0.0;
    float shadowCov = smoothstep(layer.coverageThreshold - VC_SHADOW_SOFTNESS, layer.coverageThreshold + VC_SHADOW_SOFTNESS, cov.g);
    return shadowCov * centerMask;
}

float getAbyssCloudTransmittance(
    vec2 sampleRelXZ,
    float sampleY,
    vec3 lightDirection,
    AbyssCloudLayerState layers[NUM_ABYSS_CLOUD_LAYERS],
    int maxLayerExclusive
) {
    float lightHeight = lightDirection.y;
    if (lightHeight <= 0.015) return 1.0;

    float invLightY = 1.0 / lightHeight;
    float transmittance = 1.0;

    for (int i = 0; i < NUM_ABYSS_CLOUD_LAYERS; i++) {
        if (i >= maxLayerExclusive) break;
        if (sampleY >= layers[i].shadowHeight) break;

        vec2 projXZ = sampleRelXZ + lightDirection.xz * ((layers[i].shadowHeight - sampleY) * invLightY);
        float cov = getAbyssLayerShadowCoverage(projXZ, layers[i]);
        transmittance *= 1.0 - cov * clamp(layers[i].cfg.density, 0.0, 1.0);
        if (transmittance <= 0.001) return 0.0;
    }

    return transmittance;
}

float getCloudShadow(vec3 camRelPos, vec3 lightDirection) {
    float lightHeight = lightDirection.y;
    float visibility = smoothstep(0.10, 0.22, lightHeight) * shadowFade;
    if (visibility <= 0.001) return 1.0;

    int abyssLayer = getAbyssLayer();
    vec2 camOffsetXZ = getAbyssCameraOffsetXZ(abyssLayer);
    float cloudTime = getAbyssCloudTime(worldDay);
    vec2 sampleRelXZ = camRelPos.xz + camOffsetXZ;
    float sampleY = camRelPos.y + getCameraPos().y;
    float invLightY = 1.0 / lightHeight;
    float transmittance = 1.0;

    for (int i = 0; i < NUM_ABYSS_CLOUD_LAYERS; i++) {
        AbyssCloudLayerState layer = prepareAbyssCloudLayer(i, abyssLayer, cloudTime);
        if (sampleY >= layer.shadowHeight) break;

        vec2 projXZ = sampleRelXZ + lightDirection.xz * ((layer.shadowHeight - sampleY) * invLightY);
        float cov = getAbyssLayerShadowCoverage(projXZ, layer);
        transmittance *= 1.0 - cov * clamp(layer.cfg.density, 0.0, 1.0);
        if (transmittance <= 0.001) {
            transmittance = 0.0;
            break;
        }
    }

    return mix(1.0, transmittance, VC_SHADOW_STRENGTH * visibility);
}

#endif
