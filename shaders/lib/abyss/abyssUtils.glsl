#ifndef ABYSS_UTILS_GLSL
#define ABYSS_UTILS_GLSL

#if !defined VOXY_OPAQUE && !defined VOXY_TRANSLUCENT
uniform ivec3 cameraPositionInt;
uniform vec3 cameraPositionFract;
#endif

//#define IGNOREINGAMETIME
#define ABYSS_DAY_LENGTH 1200.0

#ifdef IGNOREINGAMETIME
float abyssTimeAngle = fract(frameTimeCounter / ABYSS_DAY_LENGTH);
float abyssTimeBrightness = max(sin(abyssTimeAngle * 6.28318530718), 0.0);
float abyssTimeTicks = abyssTimeAngle * 24000.0;
float abyssShadowFade = 1.0 - (
    clamp((abyssTimeTicks - 12500.0) / 230.0, 0.0, 1.0)
    - clamp((abyssTimeTicks - 13300.0) / 220.0, 0.0, 1.0)
    + clamp((abyssTimeTicks - 22500.0) / 220.0, 0.0, 1.0)
    - clamp((abyssTimeTicks - 23200.0) / 230.0, 0.0, 1.0)
);

int abyssWorldDay = int(floor(frameTimeCounter / ABYSS_DAY_LENGTH));

#define timeAngle abyssTimeAngle
#define timeBrightness abyssTimeBrightness
#define shadowFade abyssShadowFade
#define worldDay abyssWorldDay
#endif

float getAbyssCloudTime(int day) {
    #ifdef IGNOREINGAMETIME
    return frameTimeCounter;
    #else
    return (timeAngle + float(day % 100)) * ABYSS_DAY_LENGTH;
    #endif
}

vec3 getCameraPos() {
    return vec3(cameraPositionInt) + cameraPositionFract;
}

int getAbyssLayer() {
    int x = cameraPositionInt.x;
    switch ((x + 8192) >> 14) {
        case 1:  return (x >= 15617  && x <= 17150)  ? 1  : 0;
        case 2:  return (x >= 32001  && x <= 33534)  ? 2  : 0;
        case 3:  return (x >= 48385  && x <= 49918)  ? 3  : 0;
        case 4:  return (x >= 64769  && x <= 66302)  ? 4  : 0;
        case 5:  return (x >= 80513  && x <= 83326)  ? 5  : 0;
        case 6:  return (x >= 97921  && x <= 98686)  ? 6  : 0;
        case 7:  return (x >= 114305 && x <= 115070) ? 7  : 0;
        case 8:  return (x >= 130177 && x <= 131966) ? 8  : 0;
        case 9:  return (x >= 146561 && x <= 148350) ? 10 : 0;
        case 10: return (x >= 162945 && x <= 164735) ? 11 : 0;
        case 11: return (x >= 178689 && x <= 181758) ? 12 : 0;
        case 12: return (x >= 193921 && x <= 199422) ? 13 : 0;
        case 13: return (x >= 210305 && x <= 215934) ? 14 : 0;
        case 14: return (x >= 227329 && x <= 232318) ? 15 : 0;
        default: return 0;
    }
}

ivec2 getAbyssCloudCenterInt(int abyssLayerPlayerIsIn) {
    switch (abyssLayerPlayerIsIn) {
        case 0:  return ivec2(-26, 72);
        case 1:  return ivec2(16357, 72);
        case 2:  return ivec2(32741, 72);
        case 3:  return ivec2(49125, 72);
        case 4:  return ivec2(65509, 72);
        case 5:  return ivec2(81922, -12);
        case 6:  return ivec2(98307, -12);
        case 7:  return ivec2(114691, -12);
        case 8:  return ivec2(131075, -12);
        case 10: return ivec2(147458, -12);
        case 11: return ivec2(162945, 126);
        case 14: return ivec2(211392, -1441);
        case 15: return ivec2(229769, 113);
        default: return ivec2(cameraPositionInt.x, 0);
    }
}

vec2 getAbyssCloudCenter(int abyssLayerPlayerIsIn) {
    return vec2(getAbyssCloudCenterInt(abyssLayerPlayerIsIn));
}

vec2 getAbyssCameraOffsetXZ(int abyssLayerPlayerIsIn) {
    ivec2 center = getAbyssCloudCenterInt(abyssLayerPlayerIsIn);
    return vec2(cameraPositionInt.x - center.x, cameraPositionInt.z - center.y) + cameraPositionFract.xz;
}

#endif
