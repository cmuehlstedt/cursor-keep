import {test,expect} from 'bun:test';
import {validate} from '../tools/legacy-migration/format';
import {validShortcut,defaultShortcut} from '../tools/legacy-migration/shortcut';
const note={id:'synthetic-note',text:'Synthetic archived note\nSecond line',updated:1700000000000};
function sample(){return {version:1 as const,reopen:'resume' as const,active:note.id,notes:[{...note}]};}
test('legacy archive defaults and multiline data survive normalization',()=>{const v=validate(sample());expect(v.notes[0]).toEqual(note);expect(v.shortcut).toBe(defaultShortcut);expect(v.trash).toEqual([])});
test('legacy trash and custom shortcut remain compatible',()=>{const v={...sample(),trash:[{...note,id:'deleted'}],shortcut:'CommandOrControl+Control+Alt+Shift+8'};expect(validate(v)).toEqual(v)});
test('malformed archives are rejected before conversion',()=>{for(const v of [null,{}, {...sample(),version:2},{...sample(),notes:[]},{...sample(),active:'missing'},{...sample(),notes:[note,note]},{...sample(),notes:[{...note,updated:NaN}]},{...sample(),trash:[note]},{...sample(),shortcut:'Shift+A'}])expect(()=>validate(v)).toThrow()});
test('legacy shortcut grammar accepts only unique supported modifiers and keys',()=>{for(const v of [defaultShortcut,'CommandOrControl+Control+Alt+Shift+8','Alt+F24'])expect(validShortcut(v)).toBe(true);for(const v of [null,'Shift+A','Alt+Alt+A','CommandOrControl+F25','CommandOrControl+A+B'])expect(validShortcut(v)).toBe(false)});
