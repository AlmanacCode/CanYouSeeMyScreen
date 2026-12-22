# Wispr history and clipboard can use different formats

A helper paste for a three-minute take used plain bullets and single line breaks.
The same History row had 2,837 characters of HTML and paragraph breaks in
`formattedText`, and 2,781 characters of plain text in `pastedText`. Comparing
the clipboard to HTML failed even with the correct UUID and intercepted helper
event. The app preserved the clipboard, which later held the preceding clip's link.

For completed rows use nonempty `pastedText` from the bound UUID. The original
formatted field remains necessary on older schemas and when no paste is supplied.
Never infer ownership from similar text, a recent timestamp or the latest row.
Replay with a plain-text list and a second unrelated copy. Only the former can
be recognized as the helper write after interception.
