import {spawnSync} from 'node:child_process';
import {mkdirSync,writeFileSync,readFileSync} from 'node:fs';
import {join,resolve} from 'node:path';
const root=resolve(import.meta.dir,'..'),checks:{command:string;args:string[];exitCode:number|null}[]=[];mkdirSync(join(import.meta.dir,'evidence'),{recursive:true});
writeFileSync(join(import.meta.dir,'evidence/verification.json'),JSON.stringify({checks,complete:false},null,2));
const commands=[['swift','test','--package-path','native'],['bun','test'],['bun','run','typecheck'],['bun','build.ts'],['bun','native/build.ts'],['bun','native/fixture.ts'],['bun','native/system-fixture.ts'],['swift','build','--package-path','native','-c','release','--triple','x86_64-apple-macosx13.0'],['bun','native/verify-package.ts'],['bun','native/benchmark.ts']];
for(const [command,...args]of commands){const r=spawnSync(command,args,{cwd:root,stdio:'inherit'});checks.push({command,args,exitCode:r.status});writeFileSync(join(import.meta.dir,'evidence/verification.json'),JSON.stringify({checks,complete:false},null,2));if(r.status!==0)process.exit(1)}
const integration=JSON.parse(readFileSync(join(import.meta.dir,'evidence/integration.json'),'utf8'));const build=JSON.parse(readFileSync(join(import.meta.dir,'artifacts/build.json'),'utf8'));writeFileSync(join(import.meta.dir,'evidence/verification.json'),JSON.stringify({checks,complete:true,integration,build},null,2));
