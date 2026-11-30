import 'dart:js_interop';

@JS('performance.getEntriesByType')
external JSArray<JSAny> _getEntriesByType(JSString type);

extension type _NavigationEntry(JSObject _) implements JSObject {
  external JSString get type;
}

bool get isPageReload {
  final entries = _getEntriesByType('navigation'.toJS);
  if (entries.length == 0) return false;
  return _NavigationEntry(entries[0] as JSObject).type.toDart == 'reload';
}
