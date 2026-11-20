// Pipe lifetime belongs to the desktop window. Bind an ephemeral loopback port.
const {createServer}=require('../prototypes/renderer/server.cjs');
async function main(){
  const app=createServer({port:0,desktop:true});
  await app.listen();
  console.log(JSON.stringify({port:app.server.address().port,build:app.config.build}));
  process.stdin.resume();
  process.stdin.on('end',()=>app.server.close(()=>process.exit(0)));
}
main().catch(error=>{console.error(error.message);process.exitCode=1;});
