import {readFileSync,existsSync} from 'node:fs';
import {join} from 'node:path';
export function runtimePaths(): {root:string;nativeApp:string;helperApp:string|null} {
 const file=join(import.meta.dir,'artifacts/runtime.json');
 if(!existsSync(file))throw Error('Build native artifacts first.');
 const paths=JSON.parse(readFileSync(file,'utf8'));
 if(typeof paths.nativeApp!=='string'||!existsSync(paths.nativeApp))throw Error('Build native artifacts first.');
 return paths;
}
