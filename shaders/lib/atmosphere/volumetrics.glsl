#if defined VL || (defined LPV_FOG && defined VX_SUPPORT)

#if VOLUMETRICS_RESOLUTION == 1
#if defined VC_SHADOWS && defined VOLUMETRIC_CLOUDS
#define VL_STEPS (VL_SAMPLES + 4)
#else
#define VL_STEPS VL_SAMPLES
#endif
#else
#define VL_STEPS (VL_SAMPLES * 2)
#endif

#ifdef VL
float hgPhase(float cosTheta, float g) {
    float g2 = g * g;
    return (1.0 - g2) / pow(max(1.0 + g2 - 2.0 * g * cosTheta, 0.0001), 1.5);
}

vec3 getVolumetricShadowPosition(vec3 shadowRayStart, vec3 shadowRayDirection, float sampleDistance) {
    vec3 shadowPos = shadowRayStart + shadowRayDirection * sampleDistance;
    float dist = length(shadowPos.xy);
    float distortion = dist * shadowMapBias + (1.0 - shadowMapBias);

    shadowPos.xy /= distortion;
    shadowPos.z *= 0.2;
    shadowPos = shadowPos * 0.5 + 0.5;
    shadowPos.z += 0.0512 / shadowMapResolution;

    return shadowPos;
}

#ifdef VL_SCREEN_OCCLUSION
#ifdef TAA
#include "/lib/antialiasing/jitterPattern.glsl"
#endif
vec2 volumetricJitterUV() {
    #ifdef TAA
    return jitterOffsets8[0] * 0.5 / vec2(textureSize(depthtex0, 0));
    #else
    return vec2(0.0);
    #endif
}
float volumetricScreenVisibility(vec3 position, vec3 direction) {
    vec3 start = (gbufferModelView * vec4(position, 1.0)).xyz;
    vec3 ray = mat3(gbufferModelView) * direction;
    bool front = false;
    for (int i = 0; i < 6; i++) {
        float t = float(i + 1) / 6.0;
        vec3 p = start + ray * (0.25 + t * t * shadowDistance * 2.0);
        vec4 clip = gbufferProjection * vec4(p, 1.0);
        if (clip.w <= 0.0) break;
        vec2 uv = clip.xy / clip.w * 0.5 + 0.5 + volumetricJitterUV();
        if (any(lessThanEqual(uv, vec2(0.0))) || any(greaterThanEqual(uv, vec2(1.0)))) break;
        float d = texture2D(depthtex0, uv).r;
        if (d <= 0.56) { front = false; continue; }
        vec3 surface;
        if (d < 1.0) {
            surface = ToView(vec3(uv - volumetricJitterUV(), d));
        } else {
            #ifdef VOXY
            float vxD = texture2D(vxDepthTexOpaque, uv).r;
            if (vxD >= 1.0) { front = true; continue; }
            vec4 vxS = vxProjInv * vec4((uv - volumetricJitterUV()) * 2.0 - 1.0, vxD * 2.0 - 1.0, 1.0);
            surface = vxS.xyz / vxS.w;
            #else
            front = true;
            continue;
            #endif
        }
        float behind = surface.z - p.z;
        if (behind < -0.05) front = true;
        else if (front && behind < max(0.5, -p.z * 0.025)) return 0.0;
    }
    return 1.0;
}
#endif

float getVolumetricShadow(vec3 shadowPos) {
    if (shadowPos.x <= 0.0 || shadowPos.x >= 1.0 || shadowPos.y <= 0.0 || shadowPos.y >= 1.0 || shadowPos.z <= 0.0 || shadowPos.z >= 1.0) return 0.0;
    return clamp((texture2D(shadowtex0, shadowPos.xy).r - shadowPos.z) * 65536.0, 0.0, 1.0);
}

float getUnderwaterVolumetricShadow(vec3 shadowPos, float allVisibility) {
    if (any(lessThanEqual(shadowPos, vec3(0.0))) || any(greaterThanEqual(shadowPos, vec3(1.0)))) return 0.0;
    if (allVisibility >= 0.999) return allVisibility;
    float opaqueVisibility = clamp((texture2D(shadowtex1, shadowPos.xy).r - shadowPos.z) * 65536.0, 0.0, 1.0);
    float transmission = 0.75;
    #if defined SHADOW_COLOR && defined WATER_CAUSTICS
    if (opaqueVisibility > allVisibility) {
        vec3 transmitted = texture2D(shadowcolor0, shadowPos.xy).rgb;
        transmission = clamp(0.20 + maxOf(transmitted) * 0.85, 0.20, 1.35);
    }
    #endif
    return allVisibility + max(opaqueVisibility - allVisibility, 0.0) * transmission;
}
#endif

vec4 computeVolumetricLight(vec2 coord, float depth, float dither) {
    float visibility = 1.0 - blindFactor;
    #if MC_VERSION >= 11900
          visibility *= 1.0 - darknessFactor;
    #endif
    if (visibility <= 0.001) return vec4(0.0, 0.0, 0.0, 1.0);

    vec3 nViewPos = normalize(ToView(vec3(coord, 1.0)));
    vec3 nWorldPos = normalize(mat3(gbufferModelViewInverse) * nViewPos);
    bool isSky = depth >= 0.999999;
    float sceneDistance = isSky ? 1.0e10 : length(ToView(vec3(coord, depth)));
    #ifdef VOXY
    float vxZ = min(texture2D(vxDepthTexOpaque, coord).r, texture2D(vxDepthTexTrans, coord).r);
    if (vxZ < 0.999999) {
        isSky = false;
        vec4 vxViewPos = vxProjInv * vec4(coord * 2.0 - 1.0, vxZ * 2.0 - 1.0, 1.0);
        sceneDistance = min(sceneDistance, length(vxViewPos.xyz / vxViewPos.w));
    }
    #endif
    if (sceneDistance <= 0.01) return vec4(0.0, 0.0, 0.0, 1.0);

    #if defined LPV_FOG && defined VX_SUPPORT
    vec3 voxelHalfSize = voxelVolumeSize * 0.5;
    vec3 voxelExit = (voxelHalfSize - sign(nWorldPos) * fract(cameraPosition)) / max(abs(nWorldPos), vec3(0.0001));
    float voxelMaxDistance = max(minOf(voxelExit), 0.0);
    float fogRatio = exp2(log2(voxelMaxDistance + 1.0) / VL_STEPS);
    float fogSegmentStart = 0.0;
    float fogSegmentEnd = 0.0;
    vec3 scatteredFog = vec3(0.0);
    float fogTransmittance = 1.0;
    float lpvFogIntensity = LPV_FOG_STRENGTH * mix(1.0, clamp(3.0 - eBS * sqrt(timeBrightness) - caveFactor * 2.0 + wetness * eBS, 0.75, 2.0), closedSpaceFactor);
    #endif

    #ifdef VL
    vec3 worldLightVec = normalize(mat3(gbufferModelViewInverse) * lightVec);
    float cosTheta = dot(nViewPos, lightVec);
    float forwardLobe = hgPhase(cosTheta, 0.62);
    float broadLobe = 0.45 + 0.55 * hgPhase(cosTheta, 0.18);
    float vlPhase = min(mix(broadLobe, forwardLobe, 0.45 * (0.4 + 0.6 * VL_STRENGTH_RATIO)), 4.5);

    bool underwater = isEyeInWater == 1;
    float timeScale = fmix(VL_NIGHT * 0.35, fmix(VL_MORNING_EVENING, VL_DAY, timeBrightness), sunVisibility);
    vec3 nSkyColor = normalize(skyColor + vec3(0.000001)) * fmix(vec3(1.0), biomeColor, sunVisibility * isSpecificBiome);
    vec3 fogSunColor = fmix(lightCol, nSkyColor, timeBrightness * 0.30) * (VL_STRENGTH * shadowFade * timeScale * vlPhase * (1.0 + closedSpaceFactor * 0.50) * caveFactor * 0.95);
    vec3 fogAmbientColor = ambientCol * (0.16 + 0.14 * timeBrightness) * (0.45 + 0.55 * caveFactor);
    float baseFogDensity = 0.00095 * (0.45 + FOG_DENSITY * 1.1) * (1.0 + wetness * 0.85);

    if (underwater) {
        float waterPhase = 0.55 + 0.95 * pow4(max(cosTheta, 0.0));
        float waterIntensity = VL_STRENGTH * shadowFade * mix(VL_NIGHT * 0.18, mix(VL_MORNING_EVENING, VL_DAY, timeBrightness), sunVisibility);
        fogSunColor = lightCol * vec3(0.35, 0.78, 1.0) * (waterIntensity * waterPhase * 0.35);
        fogAmbientColor = vec3(0.0);
        baseFogDensity = 0.055;
    }

    bool doVolumetricFog = baseFogDensity > 0.00001 && (maxOf(fogSunColor) > 0.0001 || maxOf(fogAmbientColor) > 0.0001);

    #if !defined LPV_FOG || !defined VX_SUPPORT
    if (!doVolumetricFog) return vec4(0.0, 0.0, 0.0, 1.0);
    #endif

    #if defined VC_SHADOWS && defined VOLUMETRIC_CLOUDS
    float vlMaxDistance = underwater ? min(float(shadowDistance), 64.0) : max(float(shadowDistance), 640.0);
    int abyssLayer = getAbyssLayer();
    vec2 camOffsetXZ = getAbyssCameraOffsetXZ(abyssLayer);
    float camY = getCameraPos().y;
    float cloudTime = getAbyssCloudTime(worldDay);
    AbyssCloudLayerState cloudLayers[NUM_ABYSS_CLOUD_LAYERS];
    for (int c = 0; c < NUM_ABYSS_CLOUD_LAYERS; c++) {
        cloudLayers[c] = prepareAbyssCloudLayer(c, abyssLayer, cloudTime);
    }
    float topCloudHeight = cloudLayers[0].shadowHeight;
    #else
    float vlMaxDistance = underwater ? min(float(shadowDistance), 64.0) : float(shadowDistance);
    float camY = getCameraPos().y;
    float topCloudHeight = FOG_HEIGHT + 128.0;
    #endif

    float vlRatio = exp2(log2(vlMaxDistance + 1.0) / VL_STEPS);
    float vlSegmentStart = 0.0;
    float vlSegmentEnd = 0.0;
    float vlTransmittance = 1.0;
    vec3 scatteredLight = vec3(0.0);

    vec3 shadowRayStart = diagonal3(shadowProjection) * shadowModelView[3].xyz + shadowProjection[3].xyz;
    vec3 shadowRayDirection = diagonal3(shadowProjection) * (mat3(shadowModelView) * nWorldPos);
    #endif

    for (int i = 0; i < VL_STEPS; i++) {
        float sampleJitter = clamp(fract(dither + float(i) * 0.61803398875), 0.05, 0.95);

        #ifdef VL
        vlSegmentEnd = (vlSegmentEnd + 1.0) * vlRatio - 1.0;
        float vlEnd = min(vlSegmentEnd, sceneDistance);
        float vlStepLength = max(vlEnd - vlSegmentStart, 0.0);

        if (doVolumetricFog && vlStepLength > 0.0) {
            float sampleDistance = mix(vlSegmentStart, vlEnd, sampleJitter);
            vec3 sampleWorldPos = nWorldPos * sampleDistance;
            float sampleY = camY + sampleWorldPos.y;

            float localDensity = baseFogDensity;
            if (!underwater) {
                float heightAtten = exp(-max(sampleY - topCloudHeight, 0.0) * 0.008);
                float abyssDepthBoost = 1.0 + clamp((topCloudHeight - sampleY) * 0.0008, 0.0, 0.75);
                localDensity *= heightAtten * abyssDepthBoost;
            }

            if (localDensity > 0.00001) {
                float vlStepTransmittance = exp(-localDensity * vlStepLength);
                float vlStepWeight = vlTransmittance * (1.0 - vlStepTransmittance);
                vlTransmittance *= vlStepTransmittance;

                float shadowDistanceFade = maxOf(abs(sampleWorldPos) / vec3(shadowDistance, shadowDistance + 64.0, shadowDistance));
                shadowDistanceFade = 1.0 - smoothstep(0.75, 1.0, shadowDistanceFade);

                float terrainVis = underwater ? 0.0 : 1.0;
                #if defined SHADOW_COLOR && defined VL_COLOR_SHADOWS
                vec3 coloredLight = vec3(0.0);
                #endif

                if (shadowDistanceFade > 0.001) {
                    vec3 shadowPos = getVolumetricShadowPosition(shadowRayStart, shadowRayDirection, sampleDistance);
                    float smVis = getVolumetricShadow(shadowPos);
                    if (underwater) {
                        smVis = getUnderwaterVolumetricShadow(shadowPos, smVis);
                        terrainVis = smVis * shadowDistanceFade;
                    } else {
                        terrainVis = mix(1.0, smVis, shadowDistanceFade);
                    }

                    #if defined SHADOW_COLOR && defined VL_COLOR_SHADOWS
                    if (!underwater && smVis < 1.0 && wetness < 0.5 && shadowPos.x > 0.0 && shadowPos.x < 1.0 && shadowPos.y > 0.0 && shadowPos.y < 1.0 && shadowPos.z > 0.0 && shadowPos.z < 1.0) {
                        float translucentDepth = texture2D(shadowtex1, shadowPos.xy).r;
                        if (translucentDepth > shadowPos.z) {
                            vec3 shadowColor = texture2D(shadowcolor0, shadowPos.xy).rgb;
                            coloredLight += shadowColor * shadowColor * (VL_STRENGTH * shadowFade * timeScale * 0.35 * (1.0 - smVis) * shadowDistanceFade * (1.0 - wetness));
                        }
                    }
                    #endif
                }

                float cloudVis = 1.0;
                #if defined VC_SHADOWS && defined VOLUMETRIC_CLOUDS
                if (shadowFade > 0.0 && sampleY < topCloudHeight) {
                    float rawCloudVis = getAbyssCloudTransmittance(camOffsetXZ + sampleWorldPos.xz, sampleY, worldLightVec, cloudLayers, NUM_ABYSS_CLOUD_LAYERS);
                    cloudVis = pow(rawCloudVis, 1.6);
                }
                #endif

                float sunVis = terrainVis * cloudVis;
                #ifdef VL_SCREEN_OCCLUSION
                if (!underwater && sunVis > 0.001 && worldLightVec.y < 0.35) {
                    sunVis *= volumetricScreenVisibility(sampleWorldPos, worldLightVec);
                }
                #endif

                vec3 sampleScatter = fogAmbientColor + fogSunColor * sunVis;
                #if defined SHADOW_COLOR && defined VL_COLOR_SHADOWS
                sampleScatter += coloredLight * cloudVis;
                #endif

                scatteredLight += sampleScatter * vlStepWeight;
            }
        }
        vlSegmentStart = vlSegmentEnd;
        #endif

        #if defined LPV_FOG && defined VX_SUPPORT
        fogSegmentEnd = (fogSegmentEnd + 1.0) * fogRatio - 1.0;
        float fogEnd = min(fogSegmentEnd, min(sceneDistance, voxelMaxDistance));
        float fogStepLength = max(fogEnd - fogSegmentStart, 0.0);

        if (fogStepLength > 0.0) {
            float fogSampleDistance = mix(fogSegmentStart, fogEnd, sampleJitter);
            vec3 fogWorldPos = nWorldPos * fogSampleDistance;
            vec3 voxelPos = worldToVoxel(fogWorldPos) / voxelVolumeSize;

            if (all(greaterThan(voxelPos, vec3(0.001))) && all(lessThan(voxelPos, vec3(0.999)))) {
                vec3 lightVolume = vec3(0.0);
                if ((frameCounter & 1) == 0) lightVolume = texture3D(floodfillSamplerCopy, voxelPos).rgb;
                else lightVolume = texture3D(floodfillSampler, voxelPos).rgb;

                if (pow(maxOf(max(lightVolume, vec3(0.0))), 1.0 / FLOODFILL_RADIUS) > 0.005) {
                    float volumeFade = maxOf(abs(fogWorldPos) / voxelHalfSize);
                          volumeFade = clamp(volumeFade, 0.0, 1.0);
                          volumeFade = 1.0 - volumeFade * volumeFade;

                    vec3 lpv = pow(max(lightVolume, vec3(0.0)), vec3(1.0 / FLOODFILL_RADIUS));
                    float localDensity = 0.01 * volumeFade * smoothstep(0.005, 0.10, maxOf(lpv));
                    float fogStepTransmittance = exp(-localDensity * fogStepLength);

                    scatteredFog += fogTransmittance * (1.0 - fogStepTransmittance) * lpv * lpvFogIntensity;
                    fogTransmittance *= fogStepTransmittance;
                }
            }
        }
        fogSegmentStart = fogSegmentEnd;
        #endif
    }

    vec3 totalScatter = vec3(0.0);
    float totalTransmittance = 1.0;
    #if defined LPV_FOG && defined VX_SUPPORT
    totalScatter += scatteredFog;
    totalTransmittance *= fogTransmittance;
    #endif
    #ifdef VL
    totalScatter += scatteredLight;
    totalTransmittance *= isSky ? mix(vlTransmittance, 1.0, 0.65) : vlTransmittance;
    #endif

    return vec4(totalScatter * visibility, mix(1.0, totalTransmittance, visibility));
}

#endif
