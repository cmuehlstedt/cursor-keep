import {spawnSync} from 'node:child_process';
import {mkdirSync,writeFileSync} from 'node:fs';
import {join,resolve} from 'node:path';
const root=resolve(import.meta.dir,'..'),checks:{command:string;args:string[];exitCode:number|null}[]=[];
mkdirSync(join(import.meta.dir,'evidence'),{recursive:true});
const commands=[['swift','test','--package-path','native','--jobs','2'],['bun','test'],['bun','run','typecheck'],['bun','run','build'],['bun','native/verify-package.ts'],['bun','run','site:build']];
for(const [command,...args]of commands){const r=spawnSync(command,args,{cwd:root,stdio:'inherit'});checks.push({command,args,exitCode:r.status});writeFileSync(join(import.meta.dir,'evidence/verification.json'),JSON.stringify({checks,complete:false,scope:'Native-only headless checks. No GUI, permission, login, private stores or legacy Electron comparison.'},null,2));if(r.status!==0)process.exit(1)}
writeFileSync(join(import.meta.dir,'evidence/verification.json'),JSON.stringify({checks,complete:true,scope:'Native-only headless checks; optional migration and GUI/system integration are separate.'},null,2));
