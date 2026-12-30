// No windows or real Keychain: explicitly synthetic safeStorage conversion checks.
import {spawnSync,spawn} from 'node:child_process';
import {mkdtempSync,writeFileSync,readFileSync,existsSync,mkdirSync} from 'node:fs';
import {join,resolve} from 'node:path';
import {runtimePaths} from '../../native/runtime';
import {stopChild} from '../../native/process';
import {validate} from './format';
import {isDeepStrictEqual} from 'node:util';
const runtime=runtimePaths();if(!runtime.helperApp)throw Error('Install/build the optional legacy-migration utility first.');
const executable=join(runtime.helperApp,'Contents/MacOS/Electron'),root=mkdtempSync('/private/tmp/keep-legacy-format-');
const archive=validate({version:1,reopen:'resume',active:'synthetic',notes:[{id:'synthetic',text:'Synthetic note\nSecond line',updated:1700000000000}],trash:[{id:'deleted',text:'Synthetic deleted',updated:1600000000000}],shortcut:'CommandOrControl+Control+Alt+Shift+8'});
function call(mode:string,store=root,input?:unknown){const r=spawnSync(executable,['--bridge-mode',mode,'--store',store,'--use-mock-keychain'],{input:input===undefined?undefined:JSON.stringify(input),encoding:'utf8',timeout:20000});if(r.status!==0)throw Error('Synthetic migration '+mode+' failed: '+r.status);return JSON.parse(r.stdout)}
const encrypted=call('seed',root,archive);writeFileSync(join(root,'notes.encrypted'),Buffer.from(encrypted.encryptedSource,'base64'),{mode:0o600});writeFileSync(join(root,'status.json'),JSON.stringify({login:false}),{mode:0o600});
const original=readFileSync(join(root,'notes.encrypted'));const exported=call('export');const verified=call('verify');const rollback=call('rollback',root,archive);const recovered=join(root,'recovered');mkdirSync(recovered);writeFileSync(join(recovered,'notes.encrypted'),Buffer.from(rollback.encryptedSource,'base64'),{mode:0o600});
const result={mockKeychain:true,exportArchive:isDeepStrictEqual(exported.archive,{...archive,login:false}),verifyArchive:isDeepStrictEqual(verified,archive),sourceUnchanged:original.equals(readFileSync(join(root,'notes.encrypted'))),rollbackReadable:isDeepStrictEqual(call('verify',recovered),archive),lockRejected:false,ownerStopped:false};
const locked=mkdtempSync('/private/tmp/keep-legacy-lock-');const owner=spawn(executable,['--bridge-mode','hold','--store',locked,'--use-mock-keychain'],{stdio:'ignore'});try{const deadline=Date.now()+15000;while(!existsSync(join(locked,'locked'))){if(Date.now()>deadline)throw Error('Synthetic lock owner not ready');await Bun.sleep(25)}const r=spawnSync(executable,['--bridge-mode','export','--store',locked,'--use-mock-keychain'],{encoding:'utf8',timeout:10000});result.lockRejected=r.status===3&&r.stdout==='';}finally{await stopChild(owner);result.ownerStopped=owner.exitCode!==null||owner.signalCode!==null}
const evidence=resolve(import.meta.dir,'../../native/evidence');mkdirSync(evidence,{recursive:true});writeFileSync(join(evidence,'legacy-migration.json'),JSON.stringify(result,null,2));console.log(JSON.stringify(result));if(!Object.values(result).every(Boolean))process.exitCode=1;
