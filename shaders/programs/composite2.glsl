#define COMPOSITE_2

// Settings //
#include "/lib/common.glsl"

#ifdef FSH

// VSH Data //
in vec2 texCoord;

// Uniforms //
uniform sampler2D colortex0;

#if defined VL || (defined LPV_FOG && defined VX_SUPPORT)
uniform int isEyeInWater;
uniform int frameCounter;

uniform sampler2D colortex8;
uniform sampler2D depthtex0;
uniform mat4 gbufferProjectionInverse;

#ifdef VOXY
uniform sampler2D vxDepthTexOpaque, vxDepthTexTrans;
uniform mat4 vxProjInv;
#endif
#endif

// Includes //
#if defined VL || (defined LPV_FOG && defined VX_SUPPORT)
#include "/lib/atmosphere/volumetricResolution.glsl"
#endif

// Main //
void main() {
	vec3 color = texture2D(colortex0, texCoord).rgb;

	#if defined VL || (defined LPV_FOG && defined VX_SUPPORT)
	if (isEyeInWater != 2) {
		ivec2 pixel = ivec2(gl_FragCoord.xy);

		#if VOLUMETRICS_RESOLUTION == 1
		vec4 volumetrics = texelFetch(colortex8, pixel, 0);
		#else
		ivec2 cell;
		vec4 tapWeights = getVolumetricTapWeights(pixel, texelFetch(depthtex0, pixel, 0).r, 1024.0, true, cell);
		vec4 volumetrics = vec4(0.0);

		for (int i = 0; i < 4; i++) {
			volumetrics += texelFetch(colortex8, getVolumetricTapCell(cell, i), 0) * tapWeights[i];
		}
		#endif

		color = color * volumetrics.a + volumetrics.rgb;
	}
	#endif

	/* DRAWBUFFERS:0 */
	gl_FragData[0].rgb = color;
}

#endif


//**//**//**//**//**//**//**//**//**//**//**//**//**//**//


#ifdef VSH

// VSH Data //
out vec2 texCoord;

// Main //
void main() {
	texCoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;

	gl_Position = ftransform();
}

#endif
