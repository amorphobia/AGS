# AGS Grapheme Splitter

**AGS** **G**rapheme **S**plitter (or **A**utohotkey **G**rapheme **S**plitter)

It split text strings by Unicode® Standard Annex (UAX) #29 and collect them into an array of strings

## Usage

```AutoHotkey
#Include "ags.ahk"
text := "Hello! 👨‍👩‍👧‍👦  café 🎉 தமிழ் 你好，𰻝𰻝面！"
graphemes := AGS.Split(text)
msg := Format("Total {} graphemes`r`n`r`n", graphemes.Length)

for grapheme in graphemes
    msg .= Format("  Grapheme {:02}:`t`"{}`"`r`n", A_Index, grapheme)

MsgBox(RTrim(msg))
```

## Thanks to

- [STGraphemeSplitter](https://github.com/DebugST/STGraphemeSplitter)
- [Unicode Standard Annex #29](https://www.unicode.org/reports/tr29/)
- Unicode Character Database [GraphemeBreakProperty.txt](https://www.unicode.org/Public/17.0.0/ucd/auxiliary/GraphemeBreakProperty.txt)
- Unicode Character Database [emoji-data.txt](https://www.unicode.org/Public/17.0.0/ucd/emoji/emoji-data.txt)

## License

[MIT](LICENSE)
