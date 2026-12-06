#ifndef VOLUMETRIC_CLOUDS_GLSL
#define VOLUMETRIC_CLOUDS_GLSL

#if defined CLOUD_PASS && VOLUMETRICS_RESOLUTION > 1
#define VC_STEP_SCALE 2
#else
#define VC_STEP_SCALE 1
#endif

const float cloudSourceBottom = 1000.0;
const float cloudSourceDepth = VC_SOURCE_DEPTH;
const float cloudSourceTop = cloudSourceBottom + cloudSourceDepth;
const float cloudSourceScale = VC_SOURCE_SCALE;

float CloudSaturate(float x) {
    return clamp(x, 0.0, 1.0);
}

float CloudStep(float x, float low, float high) {
    return smoothstep(low, high, x);
}

float CloudCubeSmooth(float x) {
    return x * x * (3.0 - 2.0 * x);
}

float CloudValue3D(vec3 pos) {
    float zCell = floor(pos.z);
    float zFraction = fract(pos.z);
    vec2 uv = pos.xy - vec2(97.0 * zCell);
    vec2 rg = textureLod(cloudNoiseSampler, uv / 512.0, 0.0).ba;
    return CloudCubeSmooth(mix(rg.x, rg.y, zFraction));
}

float getAbyssCloudShape(
    vec2 sampleRelXZ,
    float sampleY,
    vec2 coverageData,
    float centerMask,
    AbyssCloudLayerState layer,
    float detailWeight
) {
    if (centerMask <= 0.0001) return 0.0;

    float altitude = cloudSourceBottom + (sampleY - layer.cfg.height) * layer.verticalScale;
    if (altitude < cloudSourceBottom || altitude > cloudSourceTop) return 0.0;

    float attenuation = CloudStep(
        altitude,
        cloudSourceBottom + cloudSourceDepth * 0.025,
        cloudSourceTop
    );

    float coverageNoise = coverageData.r + (coverageData.r - coverageData.g) * VC_CELLULAR_SHAPING;
          coverageNoise = CloudSaturate(coverageNoise);

    float coverage = ((coverageNoise - layer.coverageBias) * layer.coverageInvRange) - attenuation;
    coverage = mix(-1.0, coverage, centerMask);
    if (coverage <= 0.0) return 0.0;

    float wFade = CloudStep(
        altitude,
        cloudSourceBottom,
        cloudSourceBottom + cloudSourceDepth * 0.33
    ) * 0.5 + 0.5;

    float h = CloudSaturate((altitude - cloudSourceBottom) / cloudSourceDepth);
    float baseGrowth = CloudStep(h, 0.00, 0.16);
    float liquidWater = fmix(0.14, 1.0, CloudStep(h, 0.12, 0.72));
    float topEntrainment = 1.0 - 0.38 * CloudStep(h, 0.74, 1.00);

    float densityFade = 4.0 * layer.cfg.density * baseGrowth * liquidWater * topEntrainment * (1.0 + cloudRain);

    float shape = coverage;
    float slope = sqrt(1.0 - CloudSaturate(shape));

    vec3 noisePos = vec3(
        sampleRelXZ.x * layer.noiseUvScale + layer.cfg.noiseOffset.x + layer.noiseDrift.x,
        altitude * cloudSourceScale - layer.verticalDrift,
        sampleRelXZ.y * layer.noiseUvScale + layer.cfg.noiseOffset.y + layer.noiseDrift.y
    );

    noisePos.xy += shape * 0.5;
    float broadNoise = CloudValue3D(noisePos * VC_BROAD_NOISE_SCALE) * VC_BROAD_NOISE_STRENGTH * wFade;

    shape -= broadNoise * slope;
    noisePos -= broadNoise * 0.5;
    if (shape <= 0.0) return 0.0;

    if (detailWeight > 0.0) {
        slope = sqrt(1.0 - CloudSaturate(shape));
        shape -= CloudValue3D(noisePos * VC_DETAIL_NOISE_SCALE) * VC_DETAIL_NOISE_STRENGTH * slope * detailWeight;
    }

    return max(shape, 0.0) * densityFade;
}

struct CloudLightingData {
    vec3 sunDirection;
    vec3 lightColorBase;
    vec3 ambientColor;
    float lightHeight;
    float phase;
    float extinction;
    float lightStepMul;
};

CloudLightingData CloudPrepareLighting(vec3 rayDir, vec3 atmosphereColor) {
    CloudLightingData lighting;
    atmosphereColor = pow(atmosphereColor, vec3(2.2)) * 2.2;
    lighting.sunDirection = normalize(mat3(gbufferModelViewInverse) * lightVec);
    lighting.lightHeight = clamp(lighting.sunDirection.y, 0.0, 1.0);
    float sunAngle = clamp(dot(rayDir, lighting.sunDirection), -1.0, 1.0);
    float forwardPhase = pow12(clamp(sunAngle * 0.5 + 0.5, 0.0, 1.0)) * shadowFade;
    lighting.phase = 1.5 + forwardPhase * 2.5;
    lighting.extinction = 0.5 - forwardPhase * 0.25;
    lighting.lightColorBase = fmix(lightCol, atmosphereColor, sunVisibility * 0.5);
    lighting.ambientColor = fmix(ambientCol, atmosphereColor * 0.25, sunVisibility * 0.5);
    lighting.lightStepMul = (0.25 + lighting.sunDirection.y * 0.25 * sunVisibility) / float(VC_LIGHT_STEPS);
    return lighting;
}

float calculateAbyssCloudTransmission(
    vec2 sampleRelXZ,
    float sampleY,
    AbyssCloudLayerState layer,
    CloudLightingData lighting
) {
    float lightStepLength = layer.bodyThickness * lighting.lightStepMul;
    float depth = 0.0;
    vec2 posXZ = sampleRelXZ + lighting.sunDirection.xz * (lightStepLength * 0.5);
    float posY = sampleY + lighting.sunDirection.y * (lightStepLength * 0.5);
    float layerTopY = layer.cfg.height + layer.bodyThickness;

    for (int i = 0; i < VC_LIGHT_STEPS; i++) {
        if (posY > layerTopY) break;
        float centerMask;
        vec2 cov = sampleAbyssCloudCoverage(posXZ, layer, centerMask);
        depth += getAbyssCloudShape(posXZ, posY, cov, centerMask, layer, 0.0) * lightStepLength;
        if (depth * lighting.extinction > 10.0) break;
        posXZ += lighting.sunDirection.xz * lightStepLength;
        posY += lighting.sunDirection.y * lightStepLength;
    }

    return exp(-depth * lighting.extinction);
}

vec3 CloudLighting(float density, float transmission, float layerDensity, CloudLightingData lighting) {
    float powder = 1.0 - exp(-density * 4.0);
    vec3 lightColor = lighting.lightColorBase * max(1.0 / max(layerDensity, 0.15), 2.0);
    return fmix(
        lighting.ambientColor * (0.6 + 0.4 * powder),
        lightColor * lighting.phase * (0.1 + 0.9 * powder) * shadowFade,
        0.01 + 0.99 * transmission * (0.25 + lighting.lightHeight * 0.75)
    );
}

void computeVolumetricClouds(inout vec4 vc, in vec3 atmosphereColor, vec3 rayDir, float sceneDistance, float dither, inout vec2 cloudRange) {
    float visibility = caveFactor * (1.0 - blindFactor);
    #if MC_VERSION >= 11900
          visibility *= 1.0 - darknessFactor;
    #endif
    if (visibility <= 0.0) return;

    int abyssLayer = getAbyssLayer();
    vec2 camOffsetXZ = getAbyssCameraOffsetXZ(abyssLayer);
    float camY = getCameraPos().y;
    float cloudTime = getAbyssCloudTime(worldDay);

    AbyssCloudLayerState layers[NUM_ABYSS_CLOUD_LAYERS];
    for (int i = 0; i < NUM_ABYSS_CLOUD_LAYERS; i++) {
        layers[i] = prepareAbyssCloudLayer(i, abyssLayer, cloudTime);
    }

    #ifdef TAA
    float samplePhase = mix(0.12, 0.88, clamp(dither, 0.0, 1.0));
    #else
    float samplePhase = mix(0.30, 0.70, clamp(dither, 0.0, 1.0));
    #endif
    vec3 skyFogColor = pow(atmosphereColor, vec3(2.2));

    CloudLightingData lighting;
    bool lightingReady = false;

    vec3 totalScattering = vec3(0.0);
    float totalTransmittance = 1.0;
    float firstCloudDistance = VC_CLOUD_MAX_DISTANCE;
    float lastCloudDistance = 0.0;
    bool lookingDown = rayDir.y < 0.0;

    for (int orderIdx = 0; orderIdx < NUM_ABYSS_CLOUD_LAYERS; orderIdx++) {
        if (totalTransmittance < VC_MIN_TRANSMITTANCE) break;

        int layerIdx = lookingDown ? orderIdx : (NUM_ABYSS_CLOUD_LAYERS - 1 - orderIdx);
        AbyssCloudLayerState layer = layers[layerIdx];

        float bottom = layer.cfg.height;
        float top = bottom + layer.cfg.thickness;

        float rayStart;
        float rayEnd;
        if (abs(rayDir.y) < 0.00001) {
            if (camY < bottom || camY > top) continue;
            rayStart = 0.0;
            rayEnd = min(sceneDistance, VC_CLOUD_MAX_DISTANCE);
        } else {
            float tBottom = (bottom - camY) / rayDir.y;
            float tTop = (top - camY) / rayDir.y;
            rayStart = max(min(tBottom, tTop), 0.0);
            rayEnd = min(max(tBottom, tTop), min(sceneDistance, VC_CLOUD_MAX_DISTANCE));
        }
        if (rayEnd <= rayStart) continue;

        float cameraBodyHeight = (camY - bottom) / layer.bodyThickness;
        float insideCloudLayer = smoothstep(0.0, 0.1, cameraBodyHeight) * (1.0 - smoothstep(0.9, 1.0, cameraBodyHeight));

        float rayLength = rayEnd - rayStart;
        float baseSourceStep = cloudSourceDepth / float(VC_CLOUD_STEPS);
        float sourceStepAtBase = rayLength * layer.verticalScale / float(VC_CLOUD_STEPS);
        float stepCoeff = 0.85 + clamp(sourceStepAtBase / baseSourceStep - 1.0, 0.0, 2.6) * 0.5;
        float targetSteps = clamp(float(VC_CLOUD_STEPS * VC_STEP_SCALE) * stepCoeff, 12.0, float(VC_CLOUD_MAX_STEPS * VC_STEP_SCALE));
        targetSteps = clamp(max(targetSteps, rayLength * insideCloudLayer / 16.0), 12.0, 256.0);
        int steps = int(ceil(targetSteps));
        float stepLength = rayLength / targetSteps;

        float sourceRayLen = length(vec3(rayDir.x * layer.horizontalScale, rayDir.y * layer.verticalScale, rayDir.z * layer.horizontalScale));
        float detailFootprint = stepLength * sourceRayLen * cloudSourceScale * VC_DETAIL_NOISE_SCALE;
        float detailWeight = 1.0 - smoothstep(0.5, 2.0, detailFootprint);

        float stratumStart = rayStart;
        vec3 layerScattering = vec3(0.0);
        float layerTransmittance = 1.0;

        for (int i = 0; i < 256; i++) {
            if (i >= steps || stratumStart >= rayEnd || layerTransmittance < VC_MIN_TRANSMITTANCE) break;
            float stratumLength = min(stepLength, rayEnd - stratumStart);
            float sampleDistance = stratumStart + stratumLength * samplePhase;
            float distanceFade = 1.0 - smoothstep(VC_CLOUD_MAX_DISTANCE * 0.25, VC_CLOUD_MAX_DISTANCE, sampleDistance);
            if (distanceFade == 0.0) break;

            vec2 sampleRelXZ = camOffsetXZ + rayDir.xz * sampleDistance;
            float sampleY = camY + rayDir.y * sampleDistance;
            float centerMask;
            vec2 coverageData = sampleAbyssCloudCoverage(sampleRelXZ, layer, centerMask);

            if (centerMask > 0.0001) {
                float density = getAbyssCloudShape(sampleRelXZ, sampleY, coverageData, centerMask, layer, detailWeight);
                if (density > 0.0) {
                    float stepTransmission = exp(-density * VC_SIGMA_T * stratumLength * sourceRayLen);
                    float stepOpacity = (1.0 - stepTransmission) * distanceFade;
                    if (stepOpacity > 0.0001) {
                        if (firstCloudDistance == VC_CLOUD_MAX_DISTANCE) firstCloudDistance = sampleDistance;
                        lastCloudDistance = max(lastCloudDistance, sampleDistance);
                        if (!lightingReady) {
                            lighting = CloudPrepareLighting(rayDir, atmosphereColor);
                            lightingReady = true;
                        }
                        float selfTrans = calculateAbyssCloudTransmission(sampleRelXZ, sampleY, layer, lighting);
                        float upperTrans = layerIdx > 0
                            ? getAbyssCloudTransmittance(sampleRelXZ, sampleY, lighting.sunDirection, layers, layerIdx)
                            : 1.0;
                        vec3 sampleColor = CloudLighting(density, selfTrans * upperTrans, layer.cfg.density, lighting);
                             sampleColor = mix(skyFogColor, sampleColor, exp(-pow2(sampleDistance * VC_SKY_FOG / 1800.0)));
                        layerScattering += sampleColor * stepOpacity * layerTransmittance;
                    }
                    layerTransmittance *= 1.0 - stepOpacity;
                }
            }

            stratumStart += stepLength;
        }

        if (layerTransmittance < 0.9999) {
            float layerAlpha = clamp((1.0 - layerTransmittance) / (1.0 - VC_MIN_TRANSMITTANCE), 0.0, 1.0) * layer.cfg.opacity;
            vec3 layerColor = layerScattering / max(1.0 - layerTransmittance, 0.0001);
            totalScattering += layerColor * layerAlpha * totalTransmittance;
            totalTransmittance *= 1.0 - layerAlpha;
        }
    }

    float opacity = clamp(1.0 - totalTransmittance, 0.0, 1.0) * visibility;
    vc.a = clamp(opacity, 0.0, 1.0);
    vc.rgb = totalScattering / max(1.0 - totalTransmittance, 0.0001);
    cloudRange = vec2(firstCloudDistance, lastCloudDistance);
}

void computeVolumetricClouds(inout vec4 vc, in vec3 atmosphereColor, vec2 coord, float z0, float dither, inout vec2 cloudRange) {
    float sceneDistance = VC_CLOUD_MAX_DISTANCE;
    if (z0 < 0.999999) sceneDistance = min(sceneDistance, length(ToView(vec3(coord, z0))));
    #ifdef VOXY
    float vxZ = min(texture2D(vxDepthTexOpaque, coord).r, texture2D(vxDepthTexTrans, coord).r);
    if (vxZ < 0.999999) {
        vec4 vxViewPos = vxProjInv * vec4(coord * 2.0 - 1.0, vxZ * 2.0 - 1.0, 1.0);
        sceneDistance = min(sceneDistance, length(vxViewPos.xyz / vxViewPos.w));
    }
    #endif

    computeVolumetricClouds(vc, atmosphereColor, normalize(mat3(gbufferModelViewInverse) * normalize(ToView(vec3(coord, 1.0)))), sceneDistance, dither, cloudRange);
}

#endif
