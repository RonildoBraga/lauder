#pragma once
namespace lauder {
inline constexpr auto pbrVertex = R"GLSL(#version 330
in vec3 vertexPosition;
in vec3 vertexNormal;
in vec2 vertexTexCoord;
in vec4 vertexColor;
uniform mat4 mvp;
uniform mat4 matModel;
uniform mat4 matNormal;
out vec3 worldPosition;
out vec3 worldNormal;
out vec2 uv;
out vec4 color;
void main() {
 worldPosition=(matModel*vec4(vertexPosition,1)).xyz;
 worldNormal=normalize(mat3(matNormal)*vertexNormal);
 uv=vertexTexCoord; color=vertexColor;
 gl_Position=mvp*vec4(vertexPosition,1);
})GLSL";
inline constexpr auto pbrFragment = R"GLSL(#version 330
in vec3 worldPosition;
in vec3 worldNormal;
in vec2 uv;
in vec4 color;
uniform sampler2D texture0;
uniform sampler2D texture2;
uniform sampler2D texture3;
uniform sampler2D texture4;
uniform sampler2D environmentMap;
uniform sampler2D shadowMap;
uniform vec3 baseColor;
uniform int surfaceType; // actor, flame, pickup, sand, approach, other stonework
uniform int warm;
uniform int lightCount;
uniform vec4 lightPositions[12]; // w = cosine of outer angle
uniform vec4 lightAxes[12]; // w = cosine of inner angle
uniform vec3 lightEnergy[12];
uniform vec4 materialValues; // roughness, metalness, normal scale, occlusion strength
uniform vec4 hasMaps; // base color, normal, ORM, AO
uniform vec3 eye;
uniform vec3 sunDirection;
uniform vec3 sunRadiance;
uniform vec3 sh[9];
uniform mat4 lightVP;
uniform float environmentRotation;
uniform float environmentStrength;
uniform float exposure;
out vec4 finalColor;
const float PI=3.14159265359;

vec3 srgb(vec3 c) { return mix(c*12.92,1.055*pow(c,vec3(1./2.4))-.055,step(vec3(.0031308),c)); }
vec3 environmentDirection(vec3 n) {
 float c=cos(environmentRotation),s=sin(environmentRotation);
 return vec3(c*n.x-s*n.z,n.y,s*n.x+c*n.z);
}
vec3 irradiance(vec3 n) {
 n=environmentDirection(n);
 return max(vec3(0),sh[0]*.282095+sh[1]*(.488603*n.y)+sh[2]*(.488603*n.z)+sh[3]*(.488603*n.x)
 +sh[4]*(1.092548*n.x*n.y)+sh[5]*(1.092548*n.y*n.z)+sh[6]*(.315392*(3*n.z*n.z-1))
 +sh[7]*(1.092548*n.x*n.z)+sh[8]*(.546274*(n.x*n.x-n.y*n.y)));
}
vec3 reflectionLevel(vec2 st,float level) {
 st=vec2(clamp(st.x,.5/128.,1.-.5/128.),clamp(st.y,.5/64.,1.-.5/64.));
 return texture(environmentMap,vec2(st.x,(st.y+level)/7.)).rgb;
}
vec3 reflection(vec3 n,float r) {
 n=environmentDirection(n);
 vec2 st=vec2(atan(n.z,n.x)/(2*PI)+.5,acos(clamp(n.y,-1.,1.))/PI);
 float level=r*6.;
 return mix(reflectionLevel(st,floor(level)),reflectionLevel(st,min(6.,floor(level)+1.)),fract(level));
}
float visibility(vec3 n) {
 vec4 projected=lightVP*vec4(worldPosition,1);
 vec3 p=projected.xyz/projected.w*.5+.5;
 if(any(lessThan(p,vec3(0)))||any(greaterThan(p,vec3(1))))return 1.;
 // Compare each nearest depth texel against this receiver plane at that texel,
 // rather than comparing a sloped surface to one constant depth across the PCF kernel.
 vec3 dx=dFdx(p),dy=dFdy(p);
 float det=dx.x*dy.y-dx.y*dy.x;
 vec2 gradient=abs(det)>1e-12?vec2(dx.z*dy.y-dy.z*dx.y,dx.x*dy.z-dy.x*dx.z)/det:vec2(0);
 float bias=.00005;
 float lit=0.;
 for(int x=-1;x<=1;x++)for(int y=-1;y<=1;y++) {
   vec2 sampleUV=(floor(p.xy*2048.)+vec2(x,y)+.5)/2048.;
   float receiver=p.z+dot(gradient,sampleUV-p.xy);
   lit+=receiver-bias<=texture(shadowMap,sampleUV).r?1.:0.;
 }
 return lit/9.;
}
void main() {
 vec3 n=normalize(worldNormal);
 // Derivative tangent frame uses the final transformed geometry and actual UVs,
 // avoiding raylib 5.5's indexed GLB tangent transformation bug. Mirrored UVs retain handedness.
 if(hasMaps.y>.5) {
  vec3 px=dFdx(worldPosition),py=dFdy(worldPosition);
  vec2 tx=dFdx(uv),ty=dFdy(uv);
  float det=tx.x*ty.y-tx.y*ty.x;
  if(abs(det)>1e-10) {
   vec3 t=(px*ty.y-py*tx.y)/det;
   vec3 b=(-px*ty.x+py*tx.x)/det;
   t=normalize(t-n*dot(n,t));
   // glTF flips image V while retaining the authored +Y normal-map frame.
   b=-normalize(cross(n,t))*sign(dot(cross(n,t),b));
   vec3 map=texture(texture2,uv).xyz*2.-1.; map.xy*=materialValues.z*(surfaceType==3 ? .32 : 1.);
   n=normalize(mat3(t,b,n)*normalize(map));
  }
 }
 vec3 albedo=baseColor*color.rgb;
 if(hasMaps.x>.5) {
   vec3 pigment=texture(texture0,uv).rgb;
   if(surfaceType==3)albedo*=mix(vec3(.86,.71,.61),pigment,.25);
   else albedo*=mix(vec3(.20,.123,.11),pigment,.42);
 }
 vec2 rm=hasMaps.z>.5?texture(texture3,uv).gb:vec2(1);
 float roughness=clamp(materialValues.x*rm.x,.045,1.);
 float metallic=clamp(materialValues.y*rm.y,0.,1.);
 float ao=hasMaps.w>.5?mix(1.,texture(texture4,uv).r,materialValues.w):1.;
 vec3 v=normalize(eye-worldPosition),l=normalize(sunDirection),h=normalize(v+l);
 float nv=max(dot(n,v),.001),nl=max(dot(n,l),0.),nh=max(dot(n,h),0.),vh=max(dot(v,h),0.);
 vec3 f0=mix(vec3(.04),albedo,metallic),f=f0+(1.-f0)*pow(1.-vh,5.);
 float a=roughness*roughness,a2=a*a,d=a2/(PI*pow(nh*nh*(a2-1.)+1.,2.));
 float k=pow(roughness+1.,2.)/8.;
 float g=nv/(nv*(1.-k)+k)*nl/(nl*(1.-k)+k);
 vec3 direct=((1.-f)*(1.-metallic)*albedo/PI+d*g*f/max(4.*nv*nl,.001))*sunRadiance*nl*visibility(normalize(worldNormal));
 // Analytic split-sum BRDF fit, paired with our GGX-filtered radiance atlas.
 vec4 r=roughness*vec4(-1.,-.0275,-.572,.022)+vec4(1.,.0425,1.04,-.04);
 float a004=min(r.x*r.x,exp2(-9.28*nv))*r.x+r.y;
 vec2 ab=vec2(-1.04,1.04)*a004+r.zw;
 vec3 fr=f0+(max(vec3(1.-roughness),f0)-f0)*pow(1.-nv,5.);
 vec3 indirect=((1.-fr)*(1.-metallic)*albedo*irradiance(n)+reflection(reflect(-v,n),roughness)*(f0*ab.x+ab.y))*environmentStrength*ao;
 // The two hearths and the cool light inside the passage also light moving actors.
 vec3 fill=vec3(0.);
 for(int i=0;i<lightCount;i++) {
   vec3 delta=lightPositions[i].xyz-worldPosition;
   float d2=dot(delta,delta);
   vec3 dir=delta*inversesqrt(max(.0001,d2));
   float outer=lightPositions[i].w;
   float cone=outer<0. ? 1. : smoothstep(outer,lightAxes[i].w,dot(-dir,lightAxes[i].xyz));
   float falloff=(outer<0. ? .91 : 1.4)/(1.+d2);
   fill+=max(0.,dot(dir,n))*cone*lightEnergy[i]*falloff;
 }
 if(warm==1) {
   if(surfaceType==5||surfaceType==2) direct=vec3(0.);
   if(surfaceType==3)direct*=vec3(1.5,1.48,1.85);
   indirect*=vec3(.94,.86,1.25);
   fill*=vec3(1.,.93,1.19);
 }
 vec3 hdr=max(vec3(0),(direct+indirect+albedo*fill/PI)*exp2(exposure));
 if(surfaceType==1)hdr=vec3(30.,albedo.g*9.,albedo.g*2.1);
 if(surfaceType==2)hdr+=albedo*.72;
 // Reinhard display mapping; Blender view transforms are intentionally not reproduced.
 finalColor=vec4(srgb(hdr/(vec3(1)+hdr)),1);
})GLSL";
}  // namespace lauder
