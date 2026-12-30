// Legacy encrypted archive validation only; no application/store implementation.
import {defaultShortcut,validShortcut} from './shortcut';
export type Note = {id:string;text:string;updated:number};
export type Data = {version:1;reopen:'resume'|'new';active:string;notes:Note[];trash?:Note[];shortcut?:string};
export function validate(value:unknown):Data {
 const d=value as Data;
 if(!d||d.version!==1||!['resume','new'].includes(d.reopen)||!Array.isArray(d.notes)||!d.notes.length||typeof d.active!=='string')throw Error('Invalid notes');
 const ids=new Set<string>();
 for(const n of d.notes){if(!n||typeof n.id!=='string'||ids.has(n.id)||typeof n.text!=='string'||!Number.isFinite(n.updated))throw Error('Invalid note');ids.add(n.id);}
 if(!ids.has(d.active))throw Error('Missing active note');
 if(d.shortcut!==undefined&&!validShortcut(d.shortcut))throw Error('Invalid shortcut');
 if(d.trash!==undefined&&(!Array.isArray(d.trash)||d.trash.some(n=>!n||typeof n.id!=='string'||typeof n.text!=='string'||!Number.isFinite(n.updated)||ids.has(n.id))))throw Error('Invalid trash');
 d.shortcut??=defaultShortcut;d.trash??=[];
 return d;
}
