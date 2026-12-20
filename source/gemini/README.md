# Gemini integrated in KFN Device Spoofer

GPL-3.0 SiriAI-derived code; original attribution retained in source.
Builds as an independently Siri-filtered dylib and configuration CLI, inside
the single com.roboa.ios26spoofer package. Gemini is off by default.
When enabled it transmits recognized Siri question text to Google's API.
API keys must never be committed; local preferences are not Keychain storage.
Siri private hooks require real iPhone X / iOS 16 testing.
Uninstall the standalone com.kfn.gemini first to avoid duplicate hooks.
