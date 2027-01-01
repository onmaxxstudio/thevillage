import 'dart:js_interop';

const _enabled = bool.fromEnvironment('VILLAGE_ANALYTICS_COLLECTION');

@JS('villageAnalyticsSupported')
external JSBoolean _supported();
@JS('villageAnalyticsChoice')
external JSBoolean _choice();
@JS('villageAnalyticsStart')
external JSBoolean _start();
@JS('villageAnalyticsSetChoice')
external JSBoolean _setChoice(JSBoolean enabled);
@JS('villageAnalyticsEvent')
external void _event(JSString name);

bool get analyticsChoiceAvailable {
  if (!_enabled) return false;
  try {
    return _supported().toDart;
  } catch (_) {
    return false;
  }
}

bool get analyticsOptedIn {
  if (!analyticsChoiceAvailable) return false;
  try {
    return _choice().toDart;
  } catch (_) {
    return false;
  }
}

void startSiteAnalytics() {
  if (!analyticsChoiceAvailable) return;
  try {
    _start();
  } catch (_) {}
}

bool setSiteAnalyticsConsent(bool enabled) {
  if (!analyticsChoiceAvailable) return false;
  try {
    return _setChoice(enabled.toJS).toDart;
  } catch (_) {
    return false;
  }
}

void recordSiteAnalyticsEvent(String name) {
  if (!analyticsOptedIn) return;
  try {
    _event(name.toJS);
  } catch (_) {}
}
