export const defaultShortcut='CommandOrControl+Shift+N';
export function validShortcut(value:unknown):value is string{return typeof value==='string'&&/^(?:(?:CommandOrControl|Control|Alt|Shift)\+){1,4}(?:[A-Z0-9]|F(?:[1-9]|1[0-9]|2[0-4])|Space|Up|Down|Left|Right)$/.test(value)&&/(CommandOrControl|Control|Alt)\+/.test(value)&&new Set(value.split('+')).size===value.split('+').length;}
