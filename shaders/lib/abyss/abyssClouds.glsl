#ifndef ABYSS_CLOUDS_GLSL
#define ABYSS_CLOUDS_GLSL

#define NUM_ABYSS_CLOUD_LAYERS 5

struct AbyssCloudLayer {
    float height;
    float thickness;
    float size;
    float bodyScale;
    float coverage;
    float density;
    float speed;
    float windAngle;
    float opacity;
    float centerHoleRadius;
    float centerHoleSoftness;
    float swirlStrength;
    vec2 noiseOffset;
};

float getAbyssLayerYShift(int abyssLayer) {
    switch (abyssLayer) {
        case 1:  return 512.0;
        case 2:  return 1024.0;
        case 3:  return 1536.0;
        case 4:  return 2048.0;
        case 5:  return 2560.0;
        case 6:  return 3072.0;
        case 7:  return 3584.0;
        case 8:  return 4096.0;
        case 10: return 4608.0;
        case 11: return 5120.0;
        case 12: return 5632.0;
        case 13: return 6144.0;
        case 14: return 6656.0;
        case 15: return 7168.0;
        default: return 0.0;
    }
}

AbyssCloudLayer getAbyssCloudLayer(int cloudLayerIndex, int abyssLayer) {
    AbyssCloudLayer layer;
    layer.height = VC_CLOUD_HEIGHT;
    layer.thickness = VC_CLOUD_THICKNESS;
    layer.size = VC_CLOUD_SIZE;
    layer.bodyScale = VC_CLOUD_BODY_SCALE;
    layer.coverage = VC_CLOUD_COVERAGE;
    layer.density = VC_CLOUD_DENSITY;
    layer.speed = VC_CLOUD_SPEED;
    layer.windAngle = VC_WIND_ANGLE;
    layer.opacity = VC_OPACITY;
    layer.centerHoleRadius = 65.0;
    layer.centerHoleSoftness = 140.0;
    layer.swirlStrength = 1.0;
    layer.noiseOffset = vec2(0.0);

    switch (cloudLayerIndex) {
        case 0:
            layer.height = 300.0;
            layer.thickness = VC_CLOUD_THICKNESS;
            layer.size = VC_CLOUD_SIZE;
            layer.bodyScale = VC_CLOUD_BODY_SCALE;
            layer.coverage = VC_CLOUD_COVERAGE;
            layer.density = VC_CLOUD_DENSITY;
            layer.speed = VC_CLOUD_SPEED;
            layer.windAngle = VC_WIND_ANGLE;
            layer.opacity = VC_OPACITY;
            layer.centerHoleRadius = 65.0;
            layer.centerHoleSoftness = 140.0;
            layer.swirlStrength = 1.0;
            layer.noiseOffset = vec2(0.0, 0.0);
            break;
        case 1:
            layer.height = -50.0;
            layer.thickness = 110.0;
            layer.size = VC_CLOUD_SIZE;
            layer.bodyScale = VC_CLOUD_BODY_SCALE;
            layer.coverage = VC_CLOUD_COVERAGE;
            layer.density = VC_CLOUD_DENSITY;
            layer.speed = VC_CLOUD_SPEED;
            layer.windAngle = VC_WIND_ANGLE;
            layer.opacity = VC_OPACITY;
            layer.centerHoleRadius = 65.0;
            layer.centerHoleSoftness = 120.0;
            layer.swirlStrength = 1.15;
            layer.noiseOffset = vec2(0.37, 0.61);
            break;
        case 2:
            layer.height = -350.0;
            layer.thickness = 120.0;
            layer.size = VC_CLOUD_SIZE;
            layer.bodyScale = VC_CLOUD_BODY_SCALE;
            layer.coverage = VC_CLOUD_COVERAGE;
            layer.density = VC_CLOUD_DENSITY;
            layer.speed = VC_CLOUD_SPEED;
            layer.windAngle = VC_WIND_ANGLE;
            layer.opacity = VC_OPACITY;
            layer.centerHoleRadius = 35.0;
            layer.centerHoleSoftness = 110.0;
            layer.swirlStrength = 1.30;
            layer.noiseOffset = vec2(0.73, 0.29);
            break;
        case 3:
            layer.height = -640.0;
            layer.thickness = 120.0;
            layer.size = VC_CLOUD_SIZE;
            layer.bodyScale = VC_CLOUD_BODY_SCALE;
            layer.coverage = VC_CLOUD_COVERAGE;
            layer.density = VC_CLOUD_DENSITY;
            layer.speed = VC_CLOUD_SPEED;
            layer.windAngle = VC_WIND_ANGLE;
            layer.opacity = VC_OPACITY;
            layer.centerHoleRadius = 25.0;
            layer.centerHoleSoftness = 110.0;
            layer.swirlStrength = 1.45;
            layer.noiseOffset = vec2(0.19, 0.83);
            break;
        case 4:
            layer.height = -1024.0;
            layer.thickness = 120.0;
            layer.size = VC_CLOUD_SIZE;
            layer.bodyScale = VC_CLOUD_BODY_SCALE;
            layer.coverage = VC_CLOUD_COVERAGE + 0.03;
            layer.density = VC_CLOUD_DENSITY;
            layer.speed = VC_CLOUD_SPEED;
            layer.windAngle = VC_WIND_ANGLE;
            layer.opacity = VC_OPACITY;
            layer.centerHoleRadius = 15.0;
            layer.centerHoleSoftness = 110.0;
            layer.swirlStrength = 1.60;
            layer.noiseOffset = vec2(0.54, 0.14);
            break;
        default:
            break;
    }

    float yShift = getAbyssLayerYShift(abyssLayer);
    layer.height += yShift;

    switch (abyssLayer) {
        case 0:
            break;
        case 1:
            break;
        case 2:
            break;
        case 3:
            break;
        case 4:
            break;
        case 5:
            break;
        case 6:
            break;
        case 7:
            break;
        case 8:
            break;
        case 10:
            break;
        case 11:
            break;
        case 12:
            break;
        case 13:
            break;
        case 14:
            break;
        case 15:
            break;
        default:
            break;
    }

    return layer;
}

#endif
