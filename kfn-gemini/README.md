# KFN Gemini for Siri — iPhone X / iOS 16 (experimental)

A **separate rootless tweak inside the KFN repository** that can route Siri's *general questions* to Google's Gemini API and let Siri read the resulting answer. Native Siri controls (calls, timers, alarms, settings) are intended to keep using Siri.

## What is and is not supported

- Supported design: press the side button or say **"Hey Siri"**, ask a question, and let the Siri text/card hook answer using Gemini when its intercepted route applies. Rootless **iOS 16**, arm64, **ElleKit**, network access and a Gemini API key are required.
- **"OK Google" as an always-on wake word is NOT implemented.** iOS 16 does not offer a supported mechanism for third-party always-on wake words when locked. Do not promise Google Assistant-style system replacement.
- This is **Gemini API**, not sign-in to the Android Gemini app: it does **not** automatically share the Android app's Google-account conversations, connected services or personal data. Answers may differ.
- The underlying Siri hooks use private classes, may vary by exact iOS version, and **must be tested on real hardware**. The CI build alone does not demonstrate successful interception or speech.

## Setup (after a successful .deb build)

1. Back up the iPhone. Install the rootless `com.kfn.gemini` .deb via Sileo only on a compatible jailbreak. Avoid having another Siri replacement tweak active at the same time.
2. Create your own key through [Google AI Studio](https://aistudio.google.com/apikey). **Never publish the key to GitHub, chat messages or screenshots.** API access may be rate-limited, unavailable to some accounts/models, or billable.
3. With a mobile terminal and the tweak installed, configure it **without including the secret in a literal shell-history command**:

   ```sh
   read -s gemini_key
   echo
   /var/jb/usr/bin/kfngemini set apiKey "$gemini_key"
   unset gemini_key
   /var/jb/usr/bin/kfngemini status
   /var/jb/usr/bin/kfngemini test "مرحبا، من أنت؟"
   ```

   If your shell does not support `read -s`, use its secure password-input option instead. Do not paste the key in the command itself.
4. By default the API uses `https://generativelanguage.googleapis.com/v1beta/openai/chat/completions` with `gemini-3.5-flash-lite`. If Google stops serving that model, use `/var/jb/usr/bin/kfngemini set model MODEL_ID` with a currently available Gemini model.
5. Activate Siri through its existing wake phrase or button and ask a non-device question. Test device commands (timers/calls) separately. The upstream hook only operates when the relevant Siri classes/card methods exist, and otherwise Siri should fall back to its normal behavior.
6. If Siri becomes unreliable, disable the tweak with `/var/jb/usr/bin/kfngemini set enabled 0`, restart Siri, or uninstall the package through Sileo.

## Build

```sh
cd kfn-gemini
make clean package FINALPACKAGE=1 DEBUG=0
```

The GitHub Actions workflow builds on macOS with Theos and checks the rootless `.deb` contents. Initial builds upload **test artifacts only** and do not automatically publish to the KFN Sileo repository. Do not distribute until compatibility, behavior and on-device crash testing pass.

## Privacy & security

The Siri hook sends **recognized question text**, rather than recorded audio, to Google Gemini. API prompts are processed by Google according to its policies. The tweak does not use your Android Gemini conversation history. The token is **not part of the .deb/source**; it is stored as a device-side preference and mirrored for Siri subprocess access, with file permissions tightened to `0600`. This is still *not* hardware-backed Keychain isolation; rooted processes and suitably privileged jailbreak software can access it. Avoid using an unrestricted or high-value key.

Logging is off by default to avoid writing spoken questions to logs. The model cannot be relied on to execute calls, set alarms or change iOS settings; those actions stay with Apple's native Siri.

## Attribution & GPL compliance

This project is a modified version of **[samwu07/SiriAI](https://github.com/samwu07/SiriAI)**, pinned to commit `2ce59f8fa9dafd40aa4c4fdcffd7c94b55efd88e` (GPL-3.0). The upstream copyright notices are retained in the source files, and the corresponding GPL-3.0 LICENSE is included here. KFN modifications: package identity, default Gemini OpenAI-compatible endpoint/model, Arabic voice prompt, removal of incompatible DeepSeek-only API parameters for Gemini, and safer default token/log handling. All derivative code in this subproject remains GPL-3.0.

This code is **independent of** the commercial SiriPlus package and does not copy its proprietary code.
