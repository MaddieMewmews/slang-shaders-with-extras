#version 450

// Retro Perceptual CRT, beam current limiter: the mean light, part 2.
// The mean of the 32 x 24 cells, followed through time as the TV's current sensor does: a 55 ms constant
// (Sony patent US 3,980,822: 50 to 60 ms, 3 or 4 fields), at 60 frames per second (1 - exp(-16.7 / 55) = 0.26).

layout(push_constant) uniform Push
{
	vec4 SourceSize;
	vec4 OriginalSize;
	vec4 OutputSize;
	uint FrameCount;
} params;

layout(std140, set = 0, binding = 0) uniform UBO
{
	mat4 MVP;
} global;

#pragma stage vertex
layout(location = 0) in vec4 Position;
layout(location = 1) in vec2 TexCoord;
layout(location = 0) out vec2 vTexCoord;

void main()
{
	gl_Position = global.MVP * Position;
	vTexCoord = TexCoord;
}

#pragma stage fragment
layout(location = 0) in vec2 vTexCoord;
layout(location = 0) out vec4 FragColor;
layout(set = 0, binding = 2) uniform sampler2D Source;

layout(set = 0, binding = 3) uniform sampler2D ABLFeedback;
void main()
{
	ivec2 s = textureSize(Source, 0);
	float sum = 0.0;
	for (int y = 0; y < s.y; y++) for (int x = 0; x < s.x; x++) sum += texelFetch(Source, ivec2(x, y), 0).r;
	float m = sum / float(s.x * s.y);
	float prev = params.FrameCount < 2u ? m : texelFetch(ABLFeedback, ivec2(0), 0).r;
	FragColor = vec4(mix(prev, m, 0.26), 0.0, 0.0, 1.0);
}
