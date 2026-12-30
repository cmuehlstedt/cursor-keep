import {app,safeStorage} from 'electron';
import {readFileSync,lstatSync,writeFileSync} from 'node:fs';
import {join,isAbsolute} from 'node:path';
import {createHash} from 'node:crypto';
import {validate} from './format';
function arg(k:string){const i=process.argv.indexOf(k);return i<0?undefined:process.argv[i+1]}
const root=arg('--store'),mode=arg('--bridge-mode');
if(!root||!isAbsolute(root)||!['export','rollback','seed','verify','hold'].includes(mode??''))process.exit(2);
if(['seed','verify','hold'].includes(mode!)&&!process.argv.includes('--use-mock-keychain'))process.exit(2);
app.setName('Cursor Notes');app.setPath('userData',root!);if(!app.requestSingleInstanceLock())process.exit(3);
function read(name:string){const p=join(root!,name);if(!lstatSync(p).isFile())throw Error('Regular file required');return readFileSync(p)}
async function input(){const chunks:Buffer[]=[];for await(const c of process.stdin)chunks.push(Buffer.from(c));return JSON.parse(Buffer.concat(chunks).toString())}
app.whenReady().then(async()=>{
 app.dock?.hide();if(mode==='hold'){writeFileSync(join(root!,'locked'),'synthetic lock');return;}if(!await safeStorage.isAsyncEncryptionAvailable())throw Error('Keychain unavailable');let response:unknown;
 if(mode==='export'){
  const bytes=read('notes.encrypted'),status=read('status.json');const data=validate(JSON.parse((await safeStorage.decryptStringAsync(bytes)).result));const meta=JSON.parse(status.toString());if(typeof meta.login!=='boolean')throw Error('Startup metadata missing');
  if(!bytes.equals(read('notes.encrypted')))throw Error('Source changed');response={archive:{...data,login:meta.login},encryptedSource:bytes.toString('base64'),statusSource:status.toString('base64'),sourceDigest:createHash('sha256').update(bytes).digest('hex')};
 }else if(mode==='verify'){
  const data=validate(JSON.parse((await safeStorage.decryptStringAsync(read('notes.encrypted'))).result));response=data;
 }else{
  const data=validate(await input());const {version,reopen,active,notes,trash,shortcut}=data;const plain=JSON.stringify({version,reopen,active,notes,trash,shortcut});const encrypted=await safeStorage.encryptStringAsync(plain);if((await safeStorage.decryptStringAsync(encrypted)).result!==plain)throw Error('Roundtrip failed');response={encryptedSource:encrypted.toString('base64')};
 }
 await new Promise<void>((resolve,reject)=>process.stdout.write(JSON.stringify(response),e=>e?reject(e):resolve()));app.quit();
}).catch(()=>{process.exitCode=1;app.quit()});
