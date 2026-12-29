#version 450

// Retro Perceptual CRT, beam current limiter: the mean light, part 1.
// The decoded picture (light, from the previous pass) reduced to 32 x 24 cells: each cell is the mean of R, G and B
// over its block of samples.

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

void main()
{
	ivec2 src = textureSize(Source, 0), cell = ivec2(floor(vTexCoord * params.OutputSize.xy));
	ivec2 a = cell * src / ivec2(params.OutputSize.xy), b = (cell + 1) * src / ivec2(params.OutputSize.xy);
	float sum = 0.0; int n = 0;
	for (int y = a.y; y < b.y; y++)
		for (int x = a.x; x < b.x; x++) { vec3 c = texelFetch(Source, ivec2(x, y), 0).rgb; sum += (c.r + c.g + c.b) / 3.0; n++; }
	FragColor = vec4(sum / float(max(n, 1)), 0.0, 0.0, 1.0);
}
