// Explicit GUI-only integration; never part of default verification.
if(process.env.CURSOR_KEEP_GUI_LEASE!=='1')throw Error('An exclusive GUI lease is required.');
import {spawnSync,spawn} from 'node:child_process';
import {mkdtempSync,writeFileSync,readFileSync,mkdirSync,existsSync} from 'node:fs';
import {join} from 'node:path';
import {isDeepStrictEqual} from 'node:util';
import {runtimePaths} from './runtime';
import {stopChild} from './process';
const paths=runtimePaths(),root=mkdtempSync('/private/tmp/keep-integration-');
if(!paths.helperApp)throw Error('Build optional migration utility first.');
const helper=join(paths.helperApp,'Contents/MacOS/Electron'),native=join(paths.nativeApp,'Contents/MacOS/CursorKeep');
const seed={version:1,reopen:'resume',active:'note-two',notes:[{id:'note-one',text:'Synthetic first thought',updated:1700000000000},{id:'note-two',text:'Synthetic active thought\nSecond line',updated:1700000001000}],trash:[{id:'deleted-one',text:'Synthetic deleted thought',updated:1600000000000}],shortcut:'CommandOrControl+Control+Alt+Shift+8'};
const encryption=spawnSync(helper,['--bridge-mode','seed','--store',root,'--use-mock-keychain'],{input:JSON.stringify(seed),encoding:'utf8'});if(encryption.status!==0)throw Error('Synthetic encryption failed');
writeFileSync(join(root,'notes.encrypted'),Buffer.from(JSON.parse(encryption.stdout).encryptedSource,'base64'),{mode:0o600});writeFileSync(join(root,'status.json'),JSON.stringify({login:true}),{mode:0o600});
const check=spawnSync(native,['--fixture','--root',root,'--self-check','--helper',paths.helperApp],{encoding:'utf8',timeout:30000});if(check.status!==0)throw Error('Native fixture failed: '+JSON.stringify({root,status:check.status,signal:check.signal,error:check.error?.message,stderr:check.stderr}));
const result=JSON.parse(readFileSync(join(root,'results.json'),'utf8'));
const restarted=spawnSync(native,['--fixture','--root',root,'--check-existing'],{encoding:'utf8',timeout:10000});result.processRestart=restarted.status===0&&readFileSync(join(root,'restart-digest'),'utf8')===readFileSync(join(root,'expected-restart-digest'),'utf8');
for(const login of [false,true]){const launchRoot=mkdtempSync('/private/tmp/keep-launch-');const probe=spawnSync(native,['--fixture','--root',launchRoot,'--launch-check',...(login?['--simulate-login']:[])],{encoding:'utf8',timeout:10000});if(probe.status!==0)throw Error('Launch-context fixture failed');const shown=JSON.parse(readFileSync(join(launchRoot,'launch.json'),'utf8')).visible;result[login?'loginLaunchHidden':'manualLaunchVisible']=shown===!login;}
const recovery=join(root,'recovery');const original=spawnSync(helper,['--bridge-mode','verify','--store',recovery,'--use-mock-keychain'],{encoding:'utf8',timeout:20000});
result.compatibilityRecoveryReader=original.status===0&&isDeepStrictEqual(JSON.parse(original.stdout),JSON.parse(readFileSync(join(root,'recovery-expected.json'),'utf8')));
const lockRoot=mkdtempSync('/private/tmp/keep-lock-');const owner=spawn(helper,['--bridge-mode','hold','--store',lockRoot,'--use-mock-keychain'],{stdio:'ignore'});
try{const start=Date.now();while(!existsSync(join(lockRoot,'locked'))){if(Date.now()-start>15000)throw Error('Profile lock unavailable');await Bun.sleep(25)}const blocked=spawnSync(helper,['--bridge-mode','export','--store',lockRoot,'--use-mock-keychain'],{encoding:'utf8',timeout:10000});result.activeLegacyRejected=blocked.status===3&&blocked.stdout==='';}finally{await stopChild(owner);}
mkdirSync(join(import.meta.dir,'evidence'),{recursive:true});writeFileSync(join(import.meta.dir,'evidence/integration.json'),JSON.stringify(result,null,2));console.log(JSON.stringify(result));if(!Object.values(result).every(Boolean))process.exitCode=1;
