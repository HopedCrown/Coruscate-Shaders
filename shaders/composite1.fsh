#version 410 compatibility

/*
!! DO NOT REMOVE !! !! DO NOT REMOVE !!

Original code is from Chocapic13' shaders and this code is modified by LIGHT Shaders
Read the terms of modification and sharing before changing something below please !
!! DO NOT REMOVE !! !! DO NOT REMOVE !!


Sharing and modification rules

Sharing a modified version of my shaders:
-You are not allowed to claim any of the code included in "Chocapic13' shaders" as your own
-You can share a modified version of my shaders if you respect the following title scheme : " -Name of the shaderpack- (Chocapic13' Shaders edit) "
-You cannot use any monetizing links
-The rules of modification and sharing have to be same as the one here (copy paste all these rules in your post), you cannot make your own rules
-I have to be clearly credited
-You cannot use any version older than "Chocapic13' Shaders V4" as a base, however you can modify older versions for personal use
-Common sense : if you want a feature from another shaderpack or want to use a piece of code found on the web, make sure the code is open source. In doubt ask the creator.
-Common sense #2 : share your modification only if you think it adds something really useful to the shaderpack(not only 2-3 constants changed)


Special level of permission; with written permission from Chocapic13, if you think your shaderpack is an huge modification from the original (code wise, the look/performance is not taken in account):
-Allows to use monetizing links
-Allows to create your own sharing rules
-Shaderpack name can be chosen
-Listed on Chocapic13' shaders official thread
-Chocapic13 still have to be clearly credited


Using this shaderpack in a video or a picture:
-You are allowed to use this shaderpack for screenshots and videos if you give the shaderpack name in the description/message
-You are allowed to use this shaderpack for monetized videos if you respect the rule above.


Minecraft website:
-The download link must redirect to the link given in the shaderpack's official thread
-You are not allowed to add any monetizing link to the shaderpack download

If you are not sure about what you are allowed to do or not, PM Chocapic13 on http://www.minecraftforum.net/
Not respecting these rules can and will result in a request of thread/download shutdown to the host/administrator, with or without warning, intellectual property stealing is punished by law.

*/

// YCoCg 5-tap cross temporal resolve pass.

// Screen-space UV coordinates used to sample all current-frame buffers.
varying vec2 texcoord;

// gaux1 is the resolved current-frame color produced by composite.fsh.
uniform sampler2D gaux1;
// colortex3 stores the resolved color from the previous frame.
uniform sampler2D colortex3;
// depthtex0 provides the depth needed to reconstruct world position and reject sky pixels.
uniform sampler2D depthtex0;

// Matrices convert the current pixel through screen, view, and world space.
uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferModelViewInverse;
// Matrices locate the same world position in the previous frame.
uniform mat4 gbufferPreviousProjection;
uniform mat4 gbufferPreviousModelView;

// Camera positions remove the world-space camera movement between frames.
uniform vec3 cameraPosition;
uniform vec3 previousCameraPosition;

// Render dimensions provide one complete pixel offset for the 5-tap cross.
uniform float viewWidth;
uniform float viewHeight;
// Near and far reconstruct depth and define the sky-depth threshold.
uniform float near;
uniform float far;

// OptiFine/Iris must not erase the previous-frame history between frames.
const bool colortex3Clear = false;

#ifdef TAA
vec3 RGBToYCoCg(vec3 rgb) {
	// Co stores orange/cyan chrominance.
	float co = rgb.r - rgb.b;
	// Temp is an intermediate value shared by the Y and Cg calculations.
	float temp = rgb.b + co * 0.5;
	// Cg stores green/magenta chrominance.
	float cg = rgb.g - temp;
	// Y stores luminance.
	float y = temp + cg * 0.5;
	return vec3(y, co, cg);
}

vec3 YCoCgToRGB(vec3 ycocg) {
	// Remove the Cg contribution to recover the shared luminance/color temp.
	float temp = ycocg.x - ycocg.z * 0.5;
	// Recover green from Cg and the shared temp.
	float g = ycocg.z + temp;
	// Recover blue from temp and orange chrominance.
	float b = temp - ycocg.y * 0.5;
	// Recover red from blue and orange chrominance.
	float r = b + ycocg.y;
	return vec3(r, g, b);
}

vec2 Reproject(vec3 screenPos) {
	// Convert the screen/depth value from 0-to-1 space to normalized device space.
	vec3 ndcPos = screenPos * 2.0 - 1.0;

	// Undo the current projection to obtain the current view-space position.
	vec4 viewPos = gbufferProjectionInverse * vec4(ndcPos, 1.0);
	viewPos /= viewPos.w;

	// Undo the current model-view transform to obtain world/player-relative position.
	vec4 worldPos = gbufferModelViewInverse * viewPos;
	// Offset by the camera delta so static world geometry remains aligned.
	worldPos.xyz += cameraPosition - previousCameraPosition;

	// Transform the position with the previous model-view and projection matrices.
	vec4 previousPos = gbufferPreviousProjection *
		(gbufferPreviousModelView * worldPos);

	// Convert previous-frame clip coordinates back to 0-to-1 screen UV.
	return previousPos.xy / previousPos.w * 0.5 + 0.5;
}

vec3 ResolveYCoCg5Tap(vec2 uv, vec3 current, vec3 history) {
	// One UV unit equals the spacing of exactly one screen pixel.
	vec2 texel = 1.0 / vec2(viewWidth, viewHeight);

	// Read the four cardinal neighbors around the center tap.
	vec3 left   = texture2D(gaux1, uv + vec2(-texel.x, 0.0)).rgb;
	vec3 right  = texture2D(gaux1, uv + vec2( texel.x, 0.0)).rgb;
	vec3 top    = texture2D(gaux1, uv + vec2(0.0, -texel.y)).rgb;
	vec3 bottom = texture2D(gaux1, uv + vec2(0.0,  texel.y)).rgb;

	// Convert the center and cross samples into YCoCg for stable clamping.
	vec3 centerYCoCg = RGBToYCoCg(current);
	vec3 leftYCoCg   = RGBToYCoCg(left);
	vec3 rightYCoCg  = RGBToYCoCg(right);
	vec3 topYCoCg    = RGBToYCoCg(top);
	vec3 bottomYCoCg = RGBToYCoCg(bottom);

	// Find the minimum YCoCg value of the five-tap neighborhood.
	vec3 neighborhoodMin = min(centerYCoCg,
		min(min(leftYCoCg, rightYCoCg), min(topYCoCg, bottomYCoCg)));
	// Find the maximum YCoCg value of the five-tap neighborhood.
	vec3 neighborhoodMax = max(centerYCoCg,
		max(max(leftYCoCg, rightYCoCg), max(topYCoCg, bottomYCoCg)));

	// Clamp reprojected history into the neighborhood bounds to prevent ghosting.
	vec3 historyYCoCg = clamp(RGBToYCoCg(history),
		neighborhoodMin, neighborhoodMax);

	// Keep 90% history and 10% current color, then restore RGB output.
	vec3 resolvedYCoCg = mix(centerYCoCg, historyYCoCg, 0.90);
	return YCoCgToRGB(resolvedYCoCg);
}
#endif


void main() {
	// Read this pass's current resolved color and preserve its alpha.
	vec4 current = texture2D(gaux1, texcoord);
	vec3 color = current.rgb;

#ifdef TAA
	// Read the linearized depth of the current screen pixel.
	float depth = texture2D(depthtex0, texcoord).r;
	// Pixels deeper than this value are treated as sky and excluded.
	float skyDepth = 1.0 - near / far / far;

	// Preserve the hand, vanilla sun/moon quads, and sky.
	if (depth > 0.56 && depth < skyDepth) {
		// Locate this current pixel in the previous frame.
		vec2 previousUV = Reproject(vec3(texcoord, depth));

		// Only sample history when its UV remains on the screen.
		if (previousUV.x >= 0.0 && previousUV.x <= 1.0 &&
			previousUV.y >= 0.0 && previousUV.y <= 1.0) {
			// Read the previous resolved frame at the reprojected UV.
			vec3 history = texture2D(colortex3, previousUV).rgb;

			// The persistent history may be empty on the first frame.
			if (length(history) > 0.001) {
				// Clamp and blend history using the YCoCg 5-tap cross.
				color = ResolveYCoCg5Tap(texcoord, color, history);
			}
		}
	}
#endif

	// Output resolved color to colortex4 and history to colortex3.
	/* DRAWBUFFERS:43 */
	gl_FragData[0] = vec4(color, current.a);
	gl_FragData[1] = vec4(color, 1.0);
}
