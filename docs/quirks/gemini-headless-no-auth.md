# Gemini headless requires a configured authentication method

Gemini CLI 0.72.0 exited 41 from a fresh temporary directory with this error:

```text
Please set an Auth method in your ~/.gemini/settings.json or specify one of the following environment variables before running: GEMINI_API_KEY, GOOGLE_GENAI_USE_VERTEXAI, GOOGLE_GENAI_USE_GCA
```

The home path is abbreviated above. A model did not run. Configure a supported
authentication method before measuring it.
