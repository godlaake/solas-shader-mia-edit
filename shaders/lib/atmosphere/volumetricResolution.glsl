#if VOLUMETRICS_RESOLUTION == 4
#define VOLUMETRICS_SHIFT 2
#elif VOLUMETRICS_RESOLUTION == 2
#define VOLUMETRICS_SHIFT 1
#else
#define VOLUMETRICS_SHIFT 0
#endif

ivec2 getVolumetricSubPixel() {
    ivec2 subPixel = ivec2(0);
    #if defined TAA && VOLUMETRICS_RESOLUTION > 1
    subPixel = ivec2(((frameCounter + 1) >> 1) & 1, frameCounter & 1);
    #if VOLUMETRICS_RESOLUTION == 4
    subPixel = subPixel * 2 + ivec2((((frameCounter >> 2) + 1) >> 1) & 1, (frameCounter >> 2) & 1);
    #endif
    #endif
    return subPixel;
}

ivec2 getVolumetricPixel() {
    return ivec2(gl_FragCoord.xy) * VOLUMETRICS_RESOLUTION + getVolumetricSubPixel();
}

#if VOLUMETRICS_RESOLUTION > 1
ivec2 getVolumetricTapCell(ivec2 cell, int i) {
    return clamp(cell + ivec2(i & 1, i >> 1), ivec2(0), textureSize(depthtex0, 0) / VOLUMETRICS_RESOLUTION - 1);
}

float getVolumetricLinearDepth(ivec2 px, float maxDistance) {
    ivec2 maxPx = textureSize(depthtex0, 0) - 1;
    px = clamp(px, ivec2(0), maxPx);

    float depth = texelFetch(depthtex0, px, 0).r;
    if (depth < 1.0) {
        vec2 depthScale = vec2(gbufferProjectionInverse[2][3] * 2.0, gbufferProjectionInverse[3][3] - gbufferProjectionInverse[2][3]);
        return min(1.0 / (depth * depthScale.x + depthScale.y), maxDistance);
    }

    #ifdef VOXY
    float vxDepth = min(texelFetch(vxDepthTexOpaque, px, 0).r, texelFetch(vxDepthTexTrans, px, 0).r);
    if (vxDepth < 1.0) {
        vec2 vxDepthScale = vec2(vxProjInv[2][3] * 2.0, vxProjInv[3][3] - vxProjInv[2][3]);
        return min(1.0 / (vxDepth * vxDepthScale.x + vxDepthScale.y), maxDistance);
    }
    #endif

    return maxDistance;
}

vec4 getVolumetricTapWeights(ivec2 pixel, float depth, float maxDistance, bool soften, out ivec2 cell) {
    ivec2 subPixel = getVolumetricSubPixel();
    ivec2 aligned = pixel - subPixel;
    ivec2 remainder = aligned & (VOLUMETRICS_RESOLUTION - 1);
    ivec2 onSample = soften ? ivec2(equal(remainder, ivec2(0))) : ivec2(0);
    int tieBreak = (pixel.x >> VOLUMETRICS_SHIFT) + (pixel.y >> VOLUMETRICS_SHIFT);
    #ifdef TAA
        tieBreak += frameCounter >> (VOLUMETRICS_SHIFT * 2);
    #endif

    cell = (aligned >> VOLUMETRICS_SHIFT) - onSample * ivec2(tieBreak & 1, (tieBreak >> 1) & 1);

    vec2 blend = mix(vec2(remainder) / float(VOLUMETRICS_RESOLUTION), vec2(0.5), vec2(onSample));
    float linearDepth = getVolumetricLinearDepth(pixel, maxDistance);
    vec4 weights = vec4(0.0);

    for (int i = 0; i < 4; i++) {
        float tapDepth = getVolumetricLinearDepth(getVolumetricTapCell(cell, i) * VOLUMETRICS_RESOLUTION + subPixel, maxDistance);
        float depthDelta = (tapDepth - linearDepth) / (tapDepth + linearDepth);
        vec2 tapBlend = mix(1.0 - blend, blend, vec2(i & 1, i >> 1));

        weights[i] = tapBlend.x * tapBlend.y / (0.001 + depthDelta * depthDelta);
    }

    return weights / (weights.x + weights.y + weights.z + weights.w);
}
#endif
