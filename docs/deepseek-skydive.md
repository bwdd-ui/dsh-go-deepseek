# Skydive on DeepSeek (and any configured model)

The Skydive lab page (`设置 › 手机操控 › Skydive 实时视觉渠道`) has a backend
switch:

- **ChatGPT** — OpenAI's realtime screen/voice service. Needs a ChatGPT
  sign-in that supports Skydive, as before.
- **DeepSeek** — no ChatGPT sign-in. The page opens an ordinary chat session
  on this phone's engine and sends the task as a message. The agent works with
  the existing phone-control tools (accessibility text, screenshots when the
  model reads images, native confirmations, taps and input). The model is
  whatever `设置 › 模型` has configured: a DeepSeek API key/account, or a
  custom provider. A DeepSeek API key is all that is needed.

How it behaves:

- The session is a normal chat in the drawer. Follow-ups continue it; **新对话**
  starts a fresh one. The model label opens the same model sheet as the chat.
- **语音通话** opens the app's voice call on that session (DeepSeek speech
  recognition and speech are used when configured).
- While DeepSeek is selected, the `手机任务优先用 Skydive` preference is
  ignored for phone tasks, so the OpenAI realtime service never takes over a
  task that was meant to run on the configured model.
- Switching backends is locked while a task is running. Both the ChatGPT and
  DeepSeek cards are disabled in that state.
- DeepSeek mode needs the local host (the phone's engine); a remote host has no
  phone-control tools for this phone.

The code:

- `app/lib/state/skydive_deepseek_state.dart` — session lifecycle and send/stop.
- `app/lib/ui/phone/skydive/skydive_deepseek_card.dart` — the DeepSeek card.
- `app/lib/state/skydive_state.dart` — persisted backend choice.
- `app/lib/state/phone_operator_state.dart` — skips the OpenAI channel in
  DeepSeek mode.

Building a side-by-side test APK (package `...dsh_app.test`, installs next to
the official app, needs an x86_64 Linux host or a GitHub-hosted runner):

```sh
bash runtime/build-runtime.sh arm64-v8a
tooling/build-apk.sh --side --no-companion --no-star --build-name 2.3.1-deepseek.1
```

Without `app/android/key.properties` the release build falls back to the debug
key, so the test APK is signed with a different key than the official release
and must stay side-by-side (do not uninstall-then-install over the official
app, and do not accept its in-app update prompt).
