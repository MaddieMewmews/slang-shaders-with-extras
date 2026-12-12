#version 450

/*
   DCI-P3 Display Correction
   
   Combines "CRT Color Profiles" by guest(r)/Dr. Venom.
   
   Modified to map Rec.709/CRT Gamuts to DCI-P3 Monitors.
*/ 

// --- Color Profile Parameters ---
#pragma parameter TARGET_PROFILE "Target Profile (Source Gamut)" 1.0 0.0 5.0 1.0 
#pragma parameter rec709_rsat "Target 0: Red Saturation Point" 0.0 -1.0 1.0 0.005
#pragma parameter rec709_gsat "Target 0: Green Saturation Point" 0.0 -1.0 1.0 0.005
#pragma parameter rec709_bsat "Target 0: Blue Saturation Point" 0.0 -1.0 1.0 0.005

// --- Gamma Parameters ---
#pragma parameter ib_target_gamma "Target Gamma (Input Content)" 2.2 0.1 5.0 0.01
#pragma parameter ib_monitor_gamma "Monitor Gamma (Output Display)" 2.2 0.1 5.0 0.01

layout(push_constant) uniform Push
{
    float TARGET_PROFILE;
    float rec709_rsat;
    float rec709_gsat;
    float rec709_bsat;
    float ib_target_gamma;
    float ib_monitor_gamma;
} params;

layout(std140, set = 0, binding = 0) uniform UBO
{
    mat4 MVP;
    vec4 OutputSize;
    vec4 OriginalSize;
    vec4 SourceSize;
    uint FrameCount;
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
 
// (ProfileRec709 global constant removed: it is now dynamically built in main() 
//  to allow push constant parameters to adjust the matrix)

// EBU Standard Phosphors
const mat3 Profile1 = 
mat3(
 0.430554,  0.222004,  0.020182,
 0.341550,  0.706655,  0.129553,
 0.178352,  0.071341,  0.939322
);

// P22 - 80s Trinitron
const mat3 Profile2 = 
mat3(
 0.396686,  0.210299,  0.006131,
 0.372504,  0.713766,  0.115356,
 0.181266,  0.075936,  0.967571
);

// P22 - 90s Trinitron
const mat3 Profile3 = 
mat3(
 0.393521,  0.212376,  0.018739,
 0.365258,  0.701060,  0.111934,
 0.191677,  0.086564,  0.958385
);

// SMPTE C
const mat3 Profile4 = 
mat3(
 0.392258,  0.209410,  0.016061,
 0.351135,  0.725680,  0.093636,
 0.166603,  0.064910,  0.850324
);

// NTSC 1953
const mat3 Profile5 = 
mat3(
 0.377923,  0.195679,  0.010514,
 0.317366,  0.722319,  0.097826,
 0.207738,  0.082002,  1.076960
);

// Transformation: XYZ to DCI-P3 (D65)
const mat3 XYZ_to_DCIP3 = 
mat3(
 2.725394,  -0.795168,   0.041242,
-1.018003,   1.689732,  -0.087639,
-0.440163,   0.022647,   1.100929
);

void main()
{
	vec3 c = texture(Source, vTexCoord).rgb;
	
    // 1. Linearize Input 
    // Uses "Target Gamma" (the gamma the content was authored for, usually 2.2 or 2.4)
	vec3 color = pow(c, vec3(params.ib_target_gamma));
	
    // Dynamic Construction of Rec.709 Matrix mapping XYZ
    // We adjust exact dimensions to manipulate their respective color saturation points.
    mat3 ProfileRec709 = 
    mat3(
     0.396686 + params.rec709_rsat,  0.210299,  0.006131,
     0.372504,  0.713766 + params.rec709_gsat,  0.115356,
     0.181266,  0.075936,  0.967571 + params.rec709_bsat
    );

    // 2. Select Source Profile (Matrix Selection)
	mat3 m_in = ProfileRec709;

	if      (params.TARGET_PROFILE == 0.0) { m_in = ProfileRec709; } 	
	else if (params.TARGET_PROFILE == 1.0) { m_in = Profile1; } 
	else if (params.TARGET_PROFILE == 2.0) { m_in = Profile2; } 
	else if (params.TARGET_PROFILE == 3.0) { m_in = Profile3; } 
	else if (params.TARGET_PROFILE == 4.0) { m_in = Profile4; } 
	else if (params.TARGET_PROFILE == 5.0) { m_in = Profile5; }
	
    // 3. Apply Transformations
    // Content RGB -> XYZ -> DCI-P3 RGB
	color = m_in * color;
	color = XYZ_to_DCIP3 * color;

    // 4. Apply Output Gamma
    // Uses "Monitor Gamma" (the actual gamma of your P3 display, usually 2.2)
	color = pow(color, vec3(1.0 / params.ib_monitor_gamma));	
	
	FragColor = vec4(color, 1.0);
}