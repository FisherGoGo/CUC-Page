// Compile a multi-size Windows resource from the project's vector source.
const { readFileSync, writeFileSync }=require("node:fs");
const sharp=require("sharp");
(async()=>{
  const base="windows/runner/resources/app_icon";
  const source=readFileSync(base+".svg");
  const sizes=[16,20,24,32,40,48,64,96,128,256];
  const head=Buffer.alloc(6+16*sizes.length);
  head.writeUInt16LE(1,2);
  head.writeUInt16LE(sizes.length,4);
  const out=[head];
  let offset=head.length;
  for (const [i,width] of sizes.entries()){
    const data=await sharp(source).resize(width,width).ensureAlpha().png().toBuffer();
    const p=6+i*16;
    head[p]=head[p+1]=width%256;
    head.writeUInt16LE(1,p+4);
    head.writeUInt16LE(32,p+6);
    head.writeUInt32LE(data.length,p+8);
    head.writeUInt32LE(offset,p+12);
    offset+=data.length;
    out.push(data);
  }
  writeFileSync(base+".ico",Buffer.concat(out));
  console.log("Generated Windows resource",sizes.length,"sizes",offset);
})();
