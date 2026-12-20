#version 330 compatibility

uniform sampler2D colortex0; // Replace with whichever buffer holds your final color

in vec2 texcoord;

/*
const int colortex15Format = RGBA8;
*/

/* RENDERTARGETS: 15 */
layout(location = 0) out vec4 fxaaInput;

void main() {
    vec3 color = texture(colortex0, texcoord).rgb;

    // 1. Apply tonemapping & gamma if not already done in an earlier pass
    // color = tonemap(color);
    // color = pow(clamp(color, 0.0, 1.0), vec3(1.0 / 2.2));

    // 2. Pack perceptual luma into alpha
    float luma = dot(color, vec3(0.299, 0.587, 0.114));

    fxaaInput = vec4(color, luma);
}
