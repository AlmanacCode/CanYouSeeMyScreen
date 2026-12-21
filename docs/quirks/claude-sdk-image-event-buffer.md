# Claude's SDK default JSON buffer can cut off full-size image reads

A bare-menu run extracted PNGs from the MP4 and opened one. The SDK exited
with `JSON message exceeded maximum buffer size of 1048576 bytes` while
receiving events. Set `ClaudeAgentOptions(max_buffer_size=64 * 1024 * 1024)`
to preserve the media event stream. This changes the local transport buffer.
The model's vision input limits are independent.
