#version 450

/*
   DCI-P3 Display Correction - Professional xyY Edition
   
   Now you can directly edit the Rec.709 source primaries in CIE 1931 xyY space:
   - Change Red/Green/Blue xy chromaticity (moves the primaries on the diagram)
   - White point xy is also editable (default = exact D65)
   - The shader automatically calculates the correct luminance scalings (Y contributions)
     so that R=G=B=1 always produces perfect white (no white-point shift).
   
   This is the mathematically correct way to edit gamuts in xyY space.
*/

#pragma parameter TARGET_PROFILE "Target Profile (0 = Custom xyY, 1-5 = CRT profiles)" 0.0 0.0 5.0 1.0

// Red primary
#pragma parameter red_x   "Red x (chromaticity)"   0.640  0.0  0.85  0.01
#pragma parameter red_y   "Red y (chromaticity)"   0.330  0.0  0.85  0.01

// Green primary
#pragma parameter green_x "Green x (chromaticity)" 0.300  0.0  0.85  0.01
#pragma parameter green_y "Green y (chromaticity)" 0.600  0.0  0.85  0.01

// Blue primary
#pragma parameter blue_x  "Blue x (chromaticity)"  0.150  0.0  0.85  0.01
#pragma parameter blue_y  "Blue y (chromaticity)"  0.060  0.0  0.85  0.01

// White point (D65 default - change if you want a different white)
#pragma parameter white_x "White x (D65 = 0.3127)" 0.3127 0.0  0.85  0.01
#pragma parameter white_y "White y (D65 = 0.3290)" 0.3290 0.0  0.85  0.01

// Gamma
#pragma parameter ib_target_gamma "Target Gamma (Input Content)" 2.2 0.1 5.0 0.01
#pragma parameter ib_monitor_gamma "Monitor Gamma (Output Display)" 2.2 0.1 5.0 0.01

layout(push_constant) uniform Push
{
    float TARGET_PROFILE;

    float red_x;   float red_y;
    float green_x; float green_y;
    float blue_x;  float blue_y;
    float white_x; float white_y;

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

// CRT Profiles (unchanged)
const mat3 Profile1 = mat3(0.430554, 0.222004, 0.020182, 0.341550, 0.706655, 0.129553, 0.178352, 0.071341, 0.939322);
const mat3 Profile2 = mat3(0.396686, 0.210299, 0.006131, 0.372504, 0.713766, 0.115356, 0.181266, 0.075936, 0.967571);
const mat3 Profile3 = mat3(0.393521, 0.212376, 0.018739, 0.365258, 0.701060, 0.111934, 0.191677, 0.086564, 0.958385);
const mat3 Profile4 = mat3(0.392258, 0.209410, 0.016061, 0.351135, 0.725680, 0.093636, 0.166603, 0.064910, 0.850324);
const mat3 Profile5 = mat3(0.377923, 0.195679, 0.010514, 0.317366, 0.722319, 0.097826, 0.207738, 0.082002, 1.076960);

// XYZ → DCI-P3 (D65)
const mat3 XYZ_to_DCIP3 = mat3(
    2.725394, -0.795168,  0.041242,
   -1.018003,  1.689732, -0.087639,
   -0.440163,  0.022647,  1.100929
);

// Convert xy chromaticity (with Y=1) to XYZ
vec3 xy_to_XYZ(float x, float y)
{
    if (y < 1e-6) y = 1e-6;
    return vec3(x / y, 1.0, (1.0 - x - y) / y);
}

void main()
{
    vec3 c = texture(Source, vTexCoord).rgb;
    
    // 1. Linearize input
    vec3 color = pow(c, vec3(params.ib_target_gamma));

    mat3 m_in;

    if (params.TARGET_PROFILE >= 1.0)
    {
        // Use one of the fixed CRT profiles
        if      (params.TARGET_PROFILE == 1.0) m_in = Profile1;
        else if (params.TARGET_PROFILE == 2.0) m_in = Profile2;
        else if (params.TARGET_PROFILE == 3.0) m_in = Profile3;
        else if (params.TARGET_PROFILE == 4.0) m_in = Profile4;
        else                                   m_in = Profile5;
    }
    else
    {
        // === PROFESSIONAL xyY → RGB→XYZ MATRIX ===
        vec3 R = xy_to_XYZ(params.red_x,   params.red_y);
        vec3 G = xy_to_XYZ(params.green_x, params.green_y);
        vec3 B = xy_to_XYZ(params.blue_x,  params.blue_y);

        mat3 P = mat3(R, G, B);                     // primary chromaticities (Y=1)

        vec3 W = xy_to_XYZ(params.white_x, params.white_y); // desired white point

        // Solve P * S = W for scaling factors S (this gives correct Y contributions)
        vec3 S = inverse(P) * W;

        // Build final matrix (primaries scaled so white point is exact)
        m_in = mat3(R * S.x, G * S.y, B * S.z);
    }

    // 3. RGB → XYZ → DCI-P3
    color = m_in * color;
    color = XYZ_to_DCIP3 * color;

    // 4. Output gamma
    color = pow(color, vec3(1.0 / params.ib_monitor_gamma));

    FragColor = vec4(color, 1.0);
}