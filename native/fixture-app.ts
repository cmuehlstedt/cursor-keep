import {execFileSync,spawnSync} from 'node:child_process';
import {mkdtempSync,mkdirSync,readFileSync,writeFileSync,readdirSync,lstatSync,readlinkSync,existsSync} from 'node:fs';
import {join} from 'node:path';
import {homedir} from 'node:os';
import {createHash,randomUUID} from 'node:crypto';
import {runtimePaths} from './runtime';

// Builds isolated automation copies; it never opens or modifies an installed app.
const runtime=runtimePaths(),root=mkdtempSync('/private/tmp/keep-gui-clones-');
function run(command:string,args:string[]){return execFileSync(command,args,{encoding:'utf8',stdio:['ignore','pipe','pipe']});}
function digest(path:string){const h=createHash('sha256');function visit(p:string,relative:string){const s=lstatSync(p);h.update(relative+'\0');if(s.isSymbolicLink())h.update('link:'+readlinkSync(p));else if(s.isDirectory()){for(const name of readdirSync(p).sort())visit(join(p,name),relative+'/'+name);}else h.update(readFileSync(p));h.update('\0');}visit(path,'');return h.digest('hex');}
const records=[];
for(const [kind,original,executableName] of [['native',runtime.nativeApp,'CursorKeep'],['electron',runtime.legacyApp,'Electron']]){
 if(existsSync(join(original,'Contents/Resources/native-migration-fixture-only'))||spawnSync('/usr/bin/plutil',['-extract','NativeMigrationFixtureOnly','raw',join(original,'Contents/Info.plist')]).status===0)throw Error('Distribution bundle is unexpectedly marked');
 const originalBundleSHA256=digest(original),app=join(root,kind+' Fixture.app');run('/usr/bin/ditto',['--norsrc',original,app]);
 const contents=join(app,'Contents'),plist=join(contents,'Info.plist'),id='com.pcbstudios.cursornotes.fixture.'+kind+'.'+randomUUID().toLowerCase();
 run('/usr/libexec/PlistBuddy',['-c',`Set :CFBundleIdentifier ${id}`,plist]);
 run('/usr/libexec/PlistBuddy',['-c','Add :NativeMigrationFixtureOnly bool true',plist]);
 writeFileSync(join(contents,'Resources/native-migration-fixture-only'),'Fixture only: explicit isolated invocation required.\n');
 run('/usr/bin/xattr',['-cr',app]);run('/usr/bin/codesign',['--force','--deep','--sign','-',app]);run('/usr/bin/codesign',['--verify','--deep','--strict',app]);
 const executable=join(contents,'MacOS',executableName),data=join(root,kind+'-data');mkdirSync(data,{mode:0o700});
 // Defensive sandbox is additional containment, never a substitute for the exit-78 guard.
 const profile=join(root,kind+'.sb');writeFileSync(profile,`(version 1)\n(allow default)\n(deny file-read* file-write* (subpath ${JSON.stringify(join(homedir(),'Library'))}))\n(deny mach-lookup (global-name "com.apple.securityd") (global-name "com.apple.pasteboard.1") (global-name "com.apple.cfprefsd.agent") (global-name "com.apple.coreservices.sharedfilelistd") (global-name "com.apple.backgroundtaskmanagementagent") (global-name "com.apple.servicemanagement.daemon"))\n`);
 const negative=spawnSync('/usr/bin/sandbox-exec',['-f',profile,executable],{encoding:'utf8',timeout:15000,env:{PATH:process.env.PATH,HOME:homedir(),TMPDIR:root}});
 const sentinel='CURSOR_KEEP_FIXTURE_GUARD_REJECT';
 if(negative.status!==78||!negative.stderr.split(/\r?\n/).includes(sentinel))throw Error(kind+' no-argument guard did not return its sentinel and exit 78: '+JSON.stringify({status:negative.status,signal:negative.signal,stderr:negative.stderr}));
 const args=kind==='native'?['--fixture','--root',data,'--fixture-guard-check']:['--fixture-guard-check','--use-mock-keychain'];
 const positive=spawnSync(executable,args,{encoding:'utf8',timeout:15000,env:{...process.env,CURSOR_KEEP_TEST_DIR:data}});
 if(positive.status!==0)throw Error(kind+' isolated guard preflight failed: '+positive.status);
 if(digest(original)!==originalBundleSHA256)throw Error('Original bundle changed');
 records.push({kind,fixtureOnly:true,app,executable,bundleIdentifier:id,original,originalBundleSHA256,fixtureBundleSHA256:digest(app),negativeExitCode:negative.status,negativeSentinel:sentinel,positiveGuardPreflightExitCode:positive.status,positiveGUIRuntime:'Requires explicit GUI lease; guard preflight is not GUI acceptance'});
}
const result={fixtureOnly:true,root,nativeApp:records[0].app,legacyApp:records[1].app,records};
writeFileSync(join(import.meta.dir,'fixture-runtime.json'),JSON.stringify(result,null,2));console.log(JSON.stringify(result,null,2));
