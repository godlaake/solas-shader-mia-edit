//Based on BSL
vec3 computeScreenSpaceShadows(vec3 viewPos, vec3 lightVector, sampler2D depthtex, mat4 projection, mat4 projectionInverse, float dither, float voxyTransparentAlpha, float shadowStrength) {
	if (voxyTransparentAlpha > 0.01 || shadowStrength <= 0.001) return vec3(1.0);
    
    float shadow = 1.0;

	float traceZ = 0.0;
	float zDelta = 0.0;

	float dist = length(viewPos);
	float distScale = clamp(dist / 64.0, 1.0, 6.0);
	float bias = 0.25 * distScale;
	float traceStep = exp2(dither * 0.5 - 2.0) * distScale;

	for (int i = 0; i < 20; i++, traceStep *= 1.38) {
		if (shadow < 0.001) break;

		vec3 tracePos = viewPos + lightVector * traceStep;
		if (tracePos.z >= 0.0) break;

		vec4 pos = projection * vec4(tracePos, 1.0);
		if (pos.w <= 0.0) break;
        pos = pos / pos.w * 0.5 + 0.5;

		if (pos.x < 0.0 || pos.x > 1.0 || pos.y < 0.0 || pos.y > 1.0) break;

		#ifdef VOXY
		traceZ = texture2D(depthtex0, pos.xy).r;
		zDelta = -tracePos.z - GetLinearDepth(traceZ, gbufferProjectionInverse);
		
		if (traceZ >= 1.0) {
		#endif
			traceZ = texture2D(depthtex, pos.xy).r;
			zDelta = -tracePos.z - GetLinearDepth(traceZ, projectionInverse);
		#ifdef VOXY
		}
		#endif

		float thickness = 4.0 * distScale + traceStep * 0.5;
		shadow *= 1.0 - smoothstep(bias, bias + 0.5 * distScale, zDelta) * smoothstep(thickness + distScale, thickness, zDelta);
	}

    #ifdef OVERWORLD
	vec3 shadowCol = clamp(ambientColSqrt / max(lightColSqrt, vec3(0.001)), vec3(0.15), vec3(1.0));
    #endif

	return mix(vec3(1.0), mix(shadowCol, vec3(1.0), shadow), shadowStrength);
}