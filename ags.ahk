/************************************************************************
 * @description **AGS** **G**rapheme **S**plitter (or **A**utohotkey 
 * **G**rapheme **S**plitter)
 * 
 * It split text strings by Unicode® Standard Annex (UAX) #29 and collect 
 * them into an array of strings
 * 
 * Major code is port from https://github.com/DebugST/STGraphemeSplitter
 * 
 * @author amorphobia
 * @date 2025/09/13
 * @version 0.1.0
 ***********************************************************************/
class AGS {

    static Split(text) {
        res := []
        AGS._Split(&res, text, 1)
        return res
    }

    static Other                 :=  0
    static CR                    :=  1
    static LF                    :=  2
    static Control               :=  3
    static Extend                :=  4
    static Regional_Indicator    :=  5
    static SpacingMark           :=  6
    static L                     :=  7
    static V                     :=  8
    static T                     :=  9
    static LV                    := 10
    static LVT                   := 11
    static Prepend               := 12
    static E_Base                := 13
    static E_Modifier            := 14
    static ZWJ                   := 15
    static Glue_After_Zwj        := 16
    static E_Base_GAZ            := 17
    static Extended_Pictographic := 18


    static CharAt(text, index) {
        return Ord(SubStr(text, index, 1))
    }
    static IsHighSurrogate(char) {
        return char >= 0xd800 && char <= 0xdbff
    }
    static IsLowSurrogate(char) {
        return char >= 0xdc00 && char <= 0xdfff
    }
    static IsHighSurrogateAt(text, index) {
        ch := AGS.CharAt(text, index)
        return AGS.IsHighSurrogate(ch)
    }
    static IsLowSurrogateAt(text, index) {
        ch := AGS.CharAt(text, index)
        return AGS.IsLowSurrogate(ch)
    }
    static CodePointAt(text, index) {
        if AGS.IsLowSurrogateAt(text, index) {
            if --index < 1
                return 0
        }
        char1 := AGS.CharAt(text, index)
        if !AGS.IsHighSurrogate(char1) {
            return char1
        }
        if index + 1 > StrLen(text)
            return 0
        char2 := AGS.CharAt(text, index + 1)
        return ((char1 & 0x03ff) << 10) + (char2 & 0x03ff) + 0x10000
    }
    static ShouldBreak(leftType, rightType, history, leftRICount) {
        ; The urles from: https://www.unicode.org/reports/tr29/#Grapheme_Cluster_Boundary_Rules

        ; Break at the start and end of text, unless the text is empty.
        ; GB1   sot     ÷   Any
        ; GB2   Any     ÷   eot
        ; for GB1 and GB2 not need code

        ; Do not break between a CR and LF. Otherwise, break before and after controls.
        ; GB3  CR × LF
        ; GB4  (Control | CR | LF) ÷
        ; GB5  ÷ (Control | CR | LF)
        if leftType == AGS.CR && rightType == AGS.LF
            return false
        if leftType == AGS.Control || leftType == AGS.CR || leftType == AGS.LF
            return true
        if rightType == AGS.Control || rightType == AGS.CR || rightType == AGS.LF
            return true

        ; Do not break Hangul syllable sequences.
        ; GB6  L × (L | V | LV | LVT)
        ; GB7  (LV | V) × (V | T)
        ; GB8  (LVT | T) × T
        if leftType == AGS.L && (rightType == AGS.L || rightType == AGS.V || rightType == AGS.LV || rightType == AGS.LVT)
            return false
        if (leftType == AGS.LV || leftType == AGS.V) && (rightType == AGS.V || rightType == AGS.T)
            return false
        if (leftType == AGS.LVT || leftType == AGS.T) && rightType == AGS.T
            return false

        ; Do not break before extending characters or ZWJ.
        ; GB9  × (Extend | ZWJ)
        if rightType == AGS.Extend || rightType == AGS.ZWJ
            return false

        ; Do not break before SpacingMarks, or after Prepend characters.
        ; GB9a × SpacingMark
        ; GB9b Prepend ×
        if rightType == AGS.SpacingMark
            return false
        if leftType == AGS.Prepend
            return false

        ; Do not break within emoji modifier sequences or emoji zwj sequences.
        ; GB11 \p{Extended_Pictographic} Extend* ZWJ × \p{Extended_Pictographic}
        if rightType == AGS.Extended_Pictographic {
            if history.Length >= 2 && history[-1] == AGS.ZWJ {
                i := history.Length - 1
                while i >= 1 {
                    switch history[i] {
                        case AGS.Extend: continue                    ; Extend*
                        case AGS.Extended_Pictographic: return false ; \p{Extended_Pictographic}
                        default: i := 0
                    }
                }
            }
        }

        ; Do not break within emoji flag sequences. That is,
        ; do not break between regional indicator (RI) symbols if there is an odd number of RI characters before the break point.
        ; GB12  sot (RI RI)* RI     ×   RI
        ; GB13  [^RI] (RI RI)* RI   ×   RI
        if Mod(leftRICount, 2) == 1 && rightType == AGS.Regional_Indicator
            return false
        return true
    }

    static BinarySearchRange(index1, index2, code, arr) {
        if index1 > index2
            return AGS.Other
        index := index1 + (index2 - index1) // 2
        if arr[index].Start > code
            return AGS.BinarySearchRange(index1, index - 1, code, arr)
        else if arr[index].End < code
            return AGS.BinarySearchRange(index + 1, index2, code, arr)
        else
            return arr[index].Type
    }

    static BreakProperty(codePoint) {
        if AGS.CodeSinglets1.Has(codePoint)
            return AGS.CodeSinglets1[codePoint]
        if AGS.CodeSinglets2.Has(codePoint)
            return AGS.CodeSinglets2[codePoint]
        if AGS.CodeSinglets3.Has(codePoint)
            return AGS.CodeSinglets3[codePoint]
        if AGS.CodeSinglets4.Has(codePoint)
            return AGS.CodeSinglets4[codePoint]
        type := AGS.BinarySearchRange(1, AGS.ControlRanges.Length, codePoint, AGS.ControlRanges)
        if type !== AGS.Other
            return type
        type := AGS.BinarySearchRange(1, AGS.ExtendRanges.Length, codePoint, AGS.ExtendRanges)
        if type !== AGS.Other
            return type
        type := AGS.BinarySearchRange(1, AGS.PrependRanges.Length, codePoint, AGS.PrependRanges)
        if type !== AGS.Other
            return type
        type := AGS.BinarySearchRange(1, AGS.SpacingMarkRanges.Length, codePoint, AGS.SpacingMarkRanges)
        if type !== AGS.Other
            return type
        type := AGS.BinarySearchRange(1, AGS.LRanges.Length, codePoint, AGS.LRanges)
        if type !== AGS.Other
            return type
        type := AGS.BinarySearchRange(1, AGS.VRanges.Length, codePoint, AGS.VRanges)
        if type !== AGS.Other
            return type
        type := AGS.BinarySearchRange(1, AGS.TRanges.Length, codePoint, AGS.TRanges)
        if type !== AGS.Other
            return type
        type := AGS.BinarySearchRange(1, AGS.Extended_PictographicRanges.Length, codePoint, AGS.Extended_PictographicRanges)
        if type !== AGS.Other
            return type
        type := AGS.BinarySearchRange(1, AGS.LVTRanges1.Length, codePoint, AGS.LVTRanges1)
        if type !== AGS.Other
            return type
        type := AGS.BinarySearchRange(1, AGS.LVTRanges2.Length, codePoint, AGS.LVTRanges2)
        if type !== AGS.Other
            return type
        type := AGS.BinarySearchRange(1, AGS.Regional_IndicatorRanges.Length, codePoint, AGS.Regional_IndicatorRanges)
        if type !== AGS.Other
            return type
        return AGS.Other
    }

    static _Split(&res, text, index) {
        cnt := 0
        RIcnt := 0
        history := []
        if !IsSet(text) || !text
            return 0

        chStartIdx := 1
        cp := AGS.CodePointAt(text, index)
        lastChLen := cp >= 0x10000 ? 2 : 1
        leftType := AGS.BreakProperty(cp)
        index += lastChLen
        chLen := lastChLen
        history.Push(leftType)
        while index <= StrLen(text) {
            cp := AGS.CodePointAt(text, index)
            lastChLen := cp >= 0x10000 ? 2 : 1
            rightType := AGS.BreakProperty(cp)
            if leftType == AGS.Regional_Indicator
                RIcnt++
            else
                RIcnt := 0
            if AGS.ShouldBreak(leftType, rightType, history, RIcnt) {
                if IsSet(res) && Type(res) = "Array"
                    res.Push(SubStr(text, chStartIdx, chLen))
                ; TODO: process callback & early return callback
                cnt++
                chStartIdx := index
                chLen := lastChLen
                history := []
            } else {
                chLen += lastChLen
            }
            history.Push(rightType)
            index += lastChLen
            leftType := rightType
        }
        if IsSet(res) && Type(res) = "Array"
            res.Push(SubStr(text, chStartIdx, chLen))
        ; TODO: callbacks
        return cnt + 1
    }

    /**
     * Ranges and singlets from Unicode Character Database (UCD)
     * https://www.unicode.org/Public/17.0.0/ucd/auxiliary/GraphemeBreakProperty.txt
     * https://www.unicode.org/Public/17.0.0/ucd/emoji/emoji-data.txt
     * 
     * Note: All ranges should be increasing
     */

    static ControlRanges := [
        { Start: 0x0000,  End: 0x0009,  Type: AGS.Control },               ;  Cc  [10] <control-0000>..<control-0009>
        { Start: 0x000B,  End: 0x000C,  Type: AGS.Control },               ;  Cc   [2] <control-000B>..<control-000C>
        { Start: 0x000E,  End: 0x001F,  Type: AGS.Control },               ;  Cc  [18] <control-000E>..<control-001F>
        { Start: 0x007F,  End: 0x009F,  Type: AGS.Control },               ;  Cc  [33] <control-007F>..<control-009F>
        { Start: 0x200E,  End: 0x200F,  Type: AGS.Control },               ;  Cf   [2] LEFT-TO-RIGHT MARK..RIGHT-TO-LEFT MARK
        { Start: 0x202A,  End: 0x202E,  Type: AGS.Control },               ;  Cf   [5] LEFT-TO-RIGHT EMBEDDING..RIGHT-TO-LEFT OVERRIDE
        { Start: 0x2060,  End: 0x2064,  Type: AGS.Control },               ;  Cf   [5] WORD JOINER..INVISIBLE PLUS
        { Start: 0x2066,  End: 0x206F,  Type: AGS.Control },               ;  Cf  [10] LEFT-TO-RIGHT ISOLATE..NOMINAL DIGIT SHAPES
        { Start: 0xFFF0,  End: 0xFFF8,  Type: AGS.Control },               ;  Cn   [9] <reserved-FFF0>..<reserved-FFF8>
        { Start: 0xFFF9,  End: 0xFFFB,  Type: AGS.Control },               ;  Cf   [3] INTERLINEAR ANNOTATION ANCHOR..INTERLINEAR ANNOTATION TERMINATOR
        { Start: 0x13430, End: 0x1343F, Type: AGS.Control },               ;  Cf  [16] EGYPTIAN HIEROGLYPH VERTICAL JOINER..EGYPTIAN HIEROGLYPH END WALLED ENCLOSURE
        { Start: 0x1BCA0, End: 0x1BCA3, Type: AGS.Control },               ;  Cf   [4] SHORTHAND FORMAT LETTER OVERLAP..SHORTHAND FORMAT UP STEP
        { Start: 0x1D173, End: 0x1D17A, Type: AGS.Control },               ;  Cf   [8] MUSICAL SYMBOL BEGIN BEAM..MUSICAL SYMBOL END PHRASE
        { Start: 0xE0002, End: 0xE001F, Type: AGS.Control },               ;  Cn  [30] <reserved-E0002>..<reserved-E001F>
        { Start: 0xE0080, End: 0xE00FF, Type: AGS.Control },               ;  Cn [128] <reserved-E0080>..<reserved-E00FF>
        { Start: 0xE01F0, End: 0xE0FFF, Type: AGS.Control },               ;  Cn [3600] <reserved-E01F0>..<reserved-E0FFF>
    ]
    static ExtendRanges := [
        { Start: 0x0300,  End: 0x036F,  Type: AGS.Extend },                ;  Mn [112] COMBINING GRAVE ACCENT..COMBINING LATIN SMALL LETTER X
        { Start: 0x0483,  End: 0x0487,  Type: AGS.Extend },                ;  Mn   [5] COMBINING CYRILLIC TITLO..COMBINING CYRILLIC POKRYTIE
        { Start: 0x0488,  End: 0x0489,  Type: AGS.Extend },                ;  Me   [2] COMBINING CYRILLIC HUNDRED THOUSANDS SIGN..COMBINING CYRILLIC MILLIONS SIGN
        { Start: 0x0591,  End: 0x05BD,  Type: AGS.Extend },                ;  Mn  [45] HEBREW ACCENT ETNAHTA..HEBREW POINT METEG
        { Start: 0x05C1,  End: 0x05C2,  Type: AGS.Extend },                ;  Mn   [2] HEBREW POINT SHIN DOT..HEBREW POINT SIN DOT
        { Start: 0x05C4,  End: 0x05C5,  Type: AGS.Extend },                ;  Mn   [2] HEBREW MARK UPPER DOT..HEBREW MARK LOWER DOT
        { Start: 0x0610,  End: 0x061A,  Type: AGS.Extend },                ;  Mn  [11] ARABIC SIGN SALLALLAHOU ALAYHE WASSALLAM..ARABIC SMALL KASRA
        { Start: 0x064B,  End: 0x065F,  Type: AGS.Extend },                ;  Mn  [21] ARABIC FATHATAN..ARABIC WAVY HAMZA BELOW
        { Start: 0x06D6,  End: 0x06DC,  Type: AGS.Extend },                ;  Mn   [7] ARABIC SMALL HIGH LIGATURE SAD WITH LAM WITH ALEF MAKSURA..ARABIC SMALL HIGH SEEN
        { Start: 0x06DF,  End: 0x06E4,  Type: AGS.Extend },                ;  Mn   [6] ARABIC SMALL HIGH ROUNDED ZERO..ARABIC SMALL HIGH MADDA
        { Start: 0x06E7,  End: 0x06E8,  Type: AGS.Extend },                ;  Mn   [2] ARABIC SMALL HIGH YEH..ARABIC SMALL HIGH NOON
        { Start: 0x06EA,  End: 0x06ED,  Type: AGS.Extend },                ;  Mn   [4] ARABIC EMPTY CENTRE LOW STOP..ARABIC SMALL LOW MEEM
        { Start: 0x0730,  End: 0x074A,  Type: AGS.Extend },                ;  Mn  [27] SYRIAC PTHAHA ABOVE..SYRIAC BARREKH
        { Start: 0x07A6,  End: 0x07B0,  Type: AGS.Extend },                ;  Mn  [11] THAANA ABAFILI..THAANA SUKUN
        { Start: 0x07EB,  End: 0x07F3,  Type: AGS.Extend },                ;  Mn   [9] NKO COMBINING SHORT HIGH TONE..NKO COMBINING DOUBLE DOT ABOVE
        { Start: 0x0816,  End: 0x0819,  Type: AGS.Extend },                ;  Mn   [4] SAMARITAN MARK IN..SAMARITAN MARK DAGESH
        { Start: 0x081B,  End: 0x0823,  Type: AGS.Extend },                ;  Mn   [9] SAMARITAN MARK EPENTHETIC YUT..SAMARITAN VOWEL SIGN A
        { Start: 0x0825,  End: 0x0827,  Type: AGS.Extend },                ;  Mn   [3] SAMARITAN VOWEL SIGN SHORT A..SAMARITAN VOWEL SIGN U
        { Start: 0x0829,  End: 0x082D,  Type: AGS.Extend },                ;  Mn   [5] SAMARITAN VOWEL SIGN LONG I..SAMARITAN MARK NEQUDAA
        { Start: 0x0859,  End: 0x085B,  Type: AGS.Extend },                ;  Mn   [3] MANDAIC AFFRICATION MARK..MANDAIC GEMINATION MARK
        { Start: 0x0897,  End: 0x089F,  Type: AGS.Extend },                ;  Mn   [9] ARABIC PEPET..ARABIC HALF MADDA OVER MADDA
        { Start: 0x08CA,  End: 0x08E1,  Type: AGS.Extend },                ;  Mn  [24] ARABIC SMALL HIGH FARSI YEH..ARABIC SMALL HIGH SIGN SAFHA
        { Start: 0x08E3,  End: 0x0902,  Type: AGS.Extend },                ;  Mn  [32] ARABIC TURNED DAMMA BELOW..DEVANAGARI SIGN ANUSVARA
        { Start: 0x0941,  End: 0x0948,  Type: AGS.Extend },                ;  Mn   [8] DEVANAGARI VOWEL SIGN U..DEVANAGARI VOWEL SIGN AI
        { Start: 0x0951,  End: 0x0957,  Type: AGS.Extend },                ;  Mn   [7] DEVANAGARI STRESS SIGN UDATTA..DEVANAGARI VOWEL SIGN UUE
        { Start: 0x0962,  End: 0x0963,  Type: AGS.Extend },                ;  Mn   [2] DEVANAGARI VOWEL SIGN VOCALIC L..DEVANAGARI VOWEL SIGN VOCALIC LL
        { Start: 0x09C1,  End: 0x09C4,  Type: AGS.Extend },                ;  Mn   [4] BENGALI VOWEL SIGN U..BENGALI VOWEL SIGN VOCALIC RR
        { Start: 0x09E2,  End: 0x09E3,  Type: AGS.Extend },                ;  Mn   [2] BENGALI VOWEL SIGN VOCALIC L..BENGALI VOWEL SIGN VOCALIC LL
        { Start: 0x0A01,  End: 0x0A02,  Type: AGS.Extend },                ;  Mn   [2] GURMUKHI SIGN ADAK BINDI..GURMUKHI SIGN BINDI
        { Start: 0x0A41,  End: 0x0A42,  Type: AGS.Extend },                ;  Mn   [2] GURMUKHI VOWEL SIGN U..GURMUKHI VOWEL SIGN UU
        { Start: 0x0A47,  End: 0x0A48,  Type: AGS.Extend },                ;  Mn   [2] GURMUKHI VOWEL SIGN EE..GURMUKHI VOWEL SIGN AI
        { Start: 0x0A4B,  End: 0x0A4D,  Type: AGS.Extend },                ;  Mn   [3] GURMUKHI VOWEL SIGN OO..GURMUKHI SIGN VIRAMA
        { Start: 0x0A70,  End: 0x0A71,  Type: AGS.Extend },                ;  Mn   [2] GURMUKHI TIPPI..GURMUKHI ADDAK
        { Start: 0x0A81,  End: 0x0A82,  Type: AGS.Extend },                ;  Mn   [2] GUJARATI SIGN CANDRABINDU..GUJARATI SIGN ANUSVARA
        { Start: 0x0AC1,  End: 0x0AC5,  Type: AGS.Extend },                ;  Mn   [5] GUJARATI VOWEL SIGN U..GUJARATI VOWEL SIGN CANDRA E
        { Start: 0x0AC7,  End: 0x0AC8,  Type: AGS.Extend },                ;  Mn   [2] GUJARATI VOWEL SIGN E..GUJARATI VOWEL SIGN AI
        { Start: 0x0AE2,  End: 0x0AE3,  Type: AGS.Extend },                ;  Mn   [2] GUJARATI VOWEL SIGN VOCALIC L..GUJARATI VOWEL SIGN VOCALIC LL
        { Start: 0x0AFA,  End: 0x0AFF,  Type: AGS.Extend },                ;  Mn   [6] GUJARATI SIGN SUKUN..GUJARATI SIGN TWO-CIRCLE NUKTA ABOVE
        { Start: 0x0B41,  End: 0x0B44,  Type: AGS.Extend },                ;  Mn   [4] ORIYA VOWEL SIGN U..ORIYA VOWEL SIGN VOCALIC RR
        { Start: 0x0B55,  End: 0x0B56,  Type: AGS.Extend },                ;  Mn   [2] ORIYA SIGN OVERLINE..ORIYA AI LENGTH MARK
        { Start: 0x0B62,  End: 0x0B63,  Type: AGS.Extend },                ;  Mn   [2] ORIYA VOWEL SIGN VOCALIC L..ORIYA VOWEL SIGN VOCALIC LL
        { Start: 0x0C3E,  End: 0x0C40,  Type: AGS.Extend },                ;  Mn   [3] TELUGU VOWEL SIGN AA..TELUGU VOWEL SIGN II
        { Start: 0x0C46,  End: 0x0C48,  Type: AGS.Extend },                ;  Mn   [3] TELUGU VOWEL SIGN E..TELUGU VOWEL SIGN AI
        { Start: 0x0C4A,  End: 0x0C4D,  Type: AGS.Extend },                ;  Mn   [4] TELUGU VOWEL SIGN O..TELUGU SIGN VIRAMA
        { Start: 0x0C55,  End: 0x0C56,  Type: AGS.Extend },                ;  Mn   [2] TELUGU LENGTH MARK..TELUGU AI LENGTH MARK
        { Start: 0x0C62,  End: 0x0C63,  Type: AGS.Extend },                ;  Mn   [2] TELUGU VOWEL SIGN VOCALIC L..TELUGU VOWEL SIGN VOCALIC LL
        { Start: 0x0CC7,  End: 0x0CC8,  Type: AGS.Extend },                ;  Mc   [2] KANNADA VOWEL SIGN EE..KANNADA VOWEL SIGN AI
        { Start: 0x0CCA,  End: 0x0CCB,  Type: AGS.Extend },                ;  Mc   [2] KANNADA VOWEL SIGN O..KANNADA VOWEL SIGN OO
        { Start: 0x0CCC,  End: 0x0CCD,  Type: AGS.Extend },                ;  Mn   [2] KANNADA VOWEL SIGN AU..KANNADA SIGN VIRAMA
        { Start: 0x0CD5,  End: 0x0CD6,  Type: AGS.Extend },                ;  Mc   [2] KANNADA LENGTH MARK..KANNADA AI LENGTH MARK
        { Start: 0x0CE2,  End: 0x0CE3,  Type: AGS.Extend },                ;  Mn   [2] KANNADA VOWEL SIGN VOCALIC L..KANNADA VOWEL SIGN VOCALIC LL
        { Start: 0x0D00,  End: 0x0D01,  Type: AGS.Extend },                ;  Mn   [2] MALAYALAM SIGN COMBINING ANUSVARA ABOVE..MALAYALAM SIGN CANDRABINDU
        { Start: 0x0D3B,  End: 0x0D3C,  Type: AGS.Extend },                ;  Mn   [2] MALAYALAM SIGN VERTICAL BAR VIRAMA..MALAYALAM SIGN CIRCULAR VIRAMA
        { Start: 0x0D41,  End: 0x0D44,  Type: AGS.Extend },                ;  Mn   [4] MALAYALAM VOWEL SIGN U..MALAYALAM VOWEL SIGN VOCALIC RR
        { Start: 0x0D62,  End: 0x0D63,  Type: AGS.Extend },                ;  Mn   [2] MALAYALAM VOWEL SIGN VOCALIC L..MALAYALAM VOWEL SIGN VOCALIC LL
        { Start: 0x0DD2,  End: 0x0DD4,  Type: AGS.Extend },                ;  Mn   [3] SINHALA VOWEL SIGN KETTI IS-PILLA..SINHALA VOWEL SIGN KETTI PAA-PILLA
        { Start: 0x0E34,  End: 0x0E3A,  Type: AGS.Extend },                ;  Mn   [7] THAI CHARACTER SARA I..THAI CHARACTER PHINTHU
        { Start: 0x0E47,  End: 0x0E4E,  Type: AGS.Extend },                ;  Mn   [8] THAI CHARACTER MAITAIKHU..THAI CHARACTER YAMAKKAN
        { Start: 0x0EB4,  End: 0x0EBC,  Type: AGS.Extend },                ;  Mn   [9] LAO VOWEL SIGN I..LAO SEMIVOWEL SIGN LO
        { Start: 0x0EC8,  End: 0x0ECE,  Type: AGS.Extend },                ;  Mn   [7] LAO TONE MAI EK..LAO YAMAKKAN
        { Start: 0x0F18,  End: 0x0F19,  Type: AGS.Extend },                ;  Mn   [2] TIBETAN ASTROLOGICAL SIGN -KHYUD PA..TIBETAN ASTROLOGICAL SIGN SDONG TSHUGS
        { Start: 0x0F71,  End: 0x0F7E,  Type: AGS.Extend },                ;  Mn  [14] TIBETAN VOWEL SIGN AA..TIBETAN SIGN RJES SU NGA RO
        { Start: 0x0F80,  End: 0x0F84,  Type: AGS.Extend },                ;  Mn   [5] TIBETAN VOWEL SIGN REVERSED I..TIBETAN MARK HALANTA
        { Start: 0x0F86,  End: 0x0F87,  Type: AGS.Extend },                ;  Mn   [2] TIBETAN SIGN LCI RTAGS..TIBETAN SIGN YANG RTAGS
        { Start: 0x0F8D,  End: 0x0F97,  Type: AGS.Extend },                ;  Mn  [11] TIBETAN SUBJOINED SIGN LCE TSA CAN..TIBETAN SUBJOINED LETTER JA
        { Start: 0x0F99,  End: 0x0FBC,  Type: AGS.Extend },                ;  Mn  [36] TIBETAN SUBJOINED LETTER NYA..TIBETAN SUBJOINED LETTER FIXED-FORM RA
        { Start: 0x102D,  End: 0x1030,  Type: AGS.Extend },                ;  Mn   [4] MYANMAR VOWEL SIGN I..MYANMAR VOWEL SIGN UU
        { Start: 0x1032,  End: 0x1037,  Type: AGS.Extend },                ;  Mn   [6] MYANMAR VOWEL SIGN AI..MYANMAR SIGN DOT BELOW
        { Start: 0x1039,  End: 0x103A,  Type: AGS.Extend },                ;  Mn   [2] MYANMAR SIGN VIRAMA..MYANMAR SIGN ASAT
        { Start: 0x103D,  End: 0x103E,  Type: AGS.Extend },                ;  Mn   [2] MYANMAR CONSONANT SIGN MEDIAL WA..MYANMAR CONSONANT SIGN MEDIAL HA
        { Start: 0x1058,  End: 0x1059,  Type: AGS.Extend },                ;  Mn   [2] MYANMAR VOWEL SIGN VOCALIC L..MYANMAR VOWEL SIGN VOCALIC LL
        { Start: 0x105E,  End: 0x1060,  Type: AGS.Extend },                ;  Mn   [3] MYANMAR CONSONANT SIGN MON MEDIAL NA..MYANMAR CONSONANT SIGN MON MEDIAL LA
        { Start: 0x1071,  End: 0x1074,  Type: AGS.Extend },                ;  Mn   [4] MYANMAR VOWEL SIGN GEBA KAREN I..MYANMAR VOWEL SIGN KAYAH EE
        { Start: 0x1085,  End: 0x1086,  Type: AGS.Extend },                ;  Mn   [2] MYANMAR VOWEL SIGN SHAN E ABOVE..MYANMAR VOWEL SIGN SHAN FINAL Y
        { Start: 0x135D,  End: 0x135F,  Type: AGS.Extend },                ;  Mn   [3] ETHIOPIC COMBINING GEMINATION AND VOWEL LENGTH MARK..ETHIOPIC COMBINING GEMINATION MARK
        { Start: 0x1712,  End: 0x1714,  Type: AGS.Extend },                ;  Mn   [3] TAGALOG VOWEL SIGN I..TAGALOG SIGN VIRAMA
        { Start: 0x1732,  End: 0x1733,  Type: AGS.Extend },                ;  Mn   [2] HANUNOO VOWEL SIGN I..HANUNOO VOWEL SIGN U
        { Start: 0x1752,  End: 0x1753,  Type: AGS.Extend },                ;  Mn   [2] BUHID VOWEL SIGN I..BUHID VOWEL SIGN U
        { Start: 0x1772,  End: 0x1773,  Type: AGS.Extend },                ;  Mn   [2] TAGBANWA VOWEL SIGN I..TAGBANWA VOWEL SIGN U
        { Start: 0x17B4,  End: 0x17B5,  Type: AGS.Extend },                ;  Mn   [2] KHMER VOWEL INHERENT AQ..KHMER VOWEL INHERENT AA
        { Start: 0x17B7,  End: 0x17BD,  Type: AGS.Extend },                ;  Mn   [7] KHMER VOWEL SIGN I..KHMER VOWEL SIGN UA
        { Start: 0x17C9,  End: 0x17D3,  Type: AGS.Extend },                ;  Mn  [11] KHMER SIGN MUUSIKATOAN..KHMER SIGN BATHAMASAT
        { Start: 0x180B,  End: 0x180D,  Type: AGS.Extend },                ;  Mn   [3] MONGOLIAN FREE VARIATION SELECTOR ONE..MONGOLIAN FREE VARIATION SELECTOR THREE
        { Start: 0x1885,  End: 0x1886,  Type: AGS.Extend },                ;  Mn   [2] MONGOLIAN LETTER ALI GALI BALUDA..MONGOLIAN LETTER ALI GALI THREE BALUDA
        { Start: 0x1920,  End: 0x1922,  Type: AGS.Extend },                ;  Mn   [3] LIMBU VOWEL SIGN A..LIMBU VOWEL SIGN U
        { Start: 0x1927,  End: 0x1928,  Type: AGS.Extend },                ;  Mn   [2] LIMBU VOWEL SIGN E..LIMBU VOWEL SIGN O
        { Start: 0x1939,  End: 0x193B,  Type: AGS.Extend },                ;  Mn   [3] LIMBU SIGN MUKPHRENG..LIMBU SIGN SA-I
        { Start: 0x1A17,  End: 0x1A18,  Type: AGS.Extend },                ;  Mn   [2] BUGINESE VOWEL SIGN I..BUGINESE VOWEL SIGN U
        { Start: 0x1A58,  End: 0x1A5E,  Type: AGS.Extend },                ;  Mn   [7] TAI THAM SIGN MAI KANG LAI..TAI THAM CONSONANT SIGN SA
        { Start: 0x1A65,  End: 0x1A6C,  Type: AGS.Extend },                ;  Mn   [8] TAI THAM VOWEL SIGN I..TAI THAM VOWEL SIGN OA BELOW
        { Start: 0x1A73,  End: 0x1A7C,  Type: AGS.Extend },                ;  Mn  [10] TAI THAM VOWEL SIGN OA ABOVE..TAI THAM SIGN KHUEN-LUE KARAN
        { Start: 0x1AB0,  End: 0x1ABD,  Type: AGS.Extend },                ;  Mn  [14] COMBINING DOUBLED CIRCUMFLEX ACCENT..COMBINING PARENTHESES BELOW
        { Start: 0x1ABF,  End: 0x1ADD,  Type: AGS.Extend },                ;  Mn  [31] COMBINING LATIN SMALL LETTER W BELOW..COMBINING DOT-AND-RING BELOW
        { Start: 0x1AE0,  End: 0x1AEB,  Type: AGS.Extend },                ;  Mn  [12] COMBINING LEFT TACK ABOVE..COMBINING DOUBLE RIGHTWARDS ARROW ABOVE
        { Start: 0x1B00,  End: 0x1B03,  Type: AGS.Extend },                ;  Mn   [4] BALINESE SIGN ULU RICEM..BALINESE SIGN SURANG
        { Start: 0x1B36,  End: 0x1B3A,  Type: AGS.Extend },                ;  Mn   [5] BALINESE VOWEL SIGN ULU..BALINESE VOWEL SIGN RA REPA
        { Start: 0x1B43,  End: 0x1B44,  Type: AGS.Extend },                ;  Mc   [2] BALINESE VOWEL SIGN PEPET TEDUNG..BALINESE ADEG ADEG
        { Start: 0x1B6B,  End: 0x1B73,  Type: AGS.Extend },                ;  Mn   [9] BALINESE MUSICAL SYMBOL COMBINING TEGEH..BALINESE MUSICAL SYMBOL COMBINING GONG
        { Start: 0x1B80,  End: 0x1B81,  Type: AGS.Extend },                ;  Mn   [2] SUNDANESE SIGN PANYECEK..SUNDANESE SIGN PANGLAYAR
        { Start: 0x1BA2,  End: 0x1BA5,  Type: AGS.Extend },                ;  Mn   [4] SUNDANESE CONSONANT SIGN PANYAKRA..SUNDANESE VOWEL SIGN PANYUKU
        { Start: 0x1BA8,  End: 0x1BA9,  Type: AGS.Extend },                ;  Mn   [2] SUNDANESE VOWEL SIGN PAMEPET..SUNDANESE VOWEL SIGN PANEULEUNG
        { Start: 0x1BAB,  End: 0x1BAD,  Type: AGS.Extend },                ;  Mn   [3] SUNDANESE SIGN VIRAMA..SUNDANESE CONSONANT SIGN PASANGAN WA
        { Start: 0x1BE8,  End: 0x1BE9,  Type: AGS.Extend },                ;  Mn   [2] BATAK VOWEL SIGN PAKPAK E..BATAK VOWEL SIGN EE
        { Start: 0x1BEF,  End: 0x1BF1,  Type: AGS.Extend },                ;  Mn   [3] BATAK VOWEL SIGN U FOR SIMALUNGUN SA..BATAK CONSONANT SIGN H
        { Start: 0x1BF2,  End: 0x1BF3,  Type: AGS.Extend },                ;  Mc   [2] BATAK PANGOLAT..BATAK PANONGONAN
        { Start: 0x1C2C,  End: 0x1C33,  Type: AGS.Extend },                ;  Mn   [8] LEPCHA VOWEL SIGN E..LEPCHA CONSONANT SIGN T
        { Start: 0x1C36,  End: 0x1C37,  Type: AGS.Extend },                ;  Mn   [2] LEPCHA SIGN RAN..LEPCHA SIGN NUKTA
        { Start: 0x1CD0,  End: 0x1CD2,  Type: AGS.Extend },                ;  Mn   [3] VEDIC TONE KARSHANA..VEDIC TONE PRENKHA
        { Start: 0x1CD4,  End: 0x1CE0,  Type: AGS.Extend },                ;  Mn  [13] VEDIC SIGN YAJURVEDIC MIDLINE SVARITA..VEDIC TONE RIGVEDIC KASHMIRI INDEPENDENT SVARITA
        { Start: 0x1CE2,  End: 0x1CE8,  Type: AGS.Extend },                ;  Mn   [7] VEDIC SIGN VISARGA SVARITA..VEDIC SIGN VISARGA ANUDATTA WITH TAIL
        { Start: 0x1CF8,  End: 0x1CF9,  Type: AGS.Extend },                ;  Mn   [2] VEDIC TONE RING ABOVE..VEDIC TONE DOUBLE RING ABOVE
        { Start: 0x1DC0,  End: 0x1DFF,  Type: AGS.Extend },                ;  Mn  [64] COMBINING DOTTED GRAVE ACCENT..COMBINING RIGHT ARROWHEAD AND DOWN ARROWHEAD BELOW
        { Start: 0x20D0,  End: 0x20DC,  Type: AGS.Extend },                ;  Mn  [13] COMBINING LEFT HARPOON ABOVE..COMBINING FOUR DOTS ABOVE
        { Start: 0x20DD,  End: 0x20E0,  Type: AGS.Extend },                ;  Me   [4] COMBINING ENCLOSING CIRCLE..COMBINING ENCLOSING CIRCLE BACKSLASH
        { Start: 0x20E2,  End: 0x20E4,  Type: AGS.Extend },                ;  Me   [3] COMBINING ENCLOSING SCREEN..COMBINING ENCLOSING UPWARD POINTING TRIANGLE
        { Start: 0x20E5,  End: 0x20F0,  Type: AGS.Extend },                ;  Mn  [12] COMBINING REVERSE SOLIDUS OVERLAY..COMBINING ASTERISK ABOVE
        { Start: 0x2CEF,  End: 0x2CF1,  Type: AGS.Extend },                ;  Mn   [3] COPTIC COMBINING NI ABOVE..COPTIC COMBINING SPIRITUS LENIS
        { Start: 0x2DE0,  End: 0x2DFF,  Type: AGS.Extend },                ;  Mn  [32] COMBINING CYRILLIC LETTER BE..COMBINING CYRILLIC LETTER IOTIFIED BIG YUS
        { Start: 0x302A,  End: 0x302D,  Type: AGS.Extend },                ;  Mn   [4] IDEOGRAPHIC LEVEL TONE MARK..IDEOGRAPHIC ENTERING TONE MARK
        { Start: 0x302E,  End: 0x302F,  Type: AGS.Extend },                ;  Mc   [2] HANGUL SINGLE DOT TONE MARK..HANGUL DOUBLE DOT TONE MARK
        { Start: 0x3099,  End: 0x309A,  Type: AGS.Extend },                ;  Mn   [2] COMBINING KATAKANA-HIRAGANA VOICED SOUND MARK..COMBINING KATAKANA-HIRAGANA SEMI-VOICED SOUND MARK
        { Start: 0xA670,  End: 0xA672,  Type: AGS.Extend },                ;  Me   [3] COMBINING CYRILLIC TEN MILLIONS SIGN..COMBINING CYRILLIC THOUSAND MILLIONS SIGN
        { Start: 0xA674,  End: 0xA67D,  Type: AGS.Extend },                ;  Mn  [10] COMBINING CYRILLIC LETTER UKRAINIAN IE..COMBINING CYRILLIC PAYEROK
        { Start: 0xA69E,  End: 0xA69F,  Type: AGS.Extend },                ;  Mn   [2] COMBINING CYRILLIC LETTER EF..COMBINING CYRILLIC LETTER IOTIFIED E
        { Start: 0xA6F0,  End: 0xA6F1,  Type: AGS.Extend },                ;  Mn   [2] BAMUM COMBINING MARK KOQNDON..BAMUM COMBINING MARK TUKWENTIS
        { Start: 0xA825,  End: 0xA826,  Type: AGS.Extend },                ;  Mn   [2] SYLOTI NAGRI VOWEL SIGN U..SYLOTI NAGRI VOWEL SIGN E
        { Start: 0xA8C4,  End: 0xA8C5,  Type: AGS.Extend },                ;  Mn   [2] SAURASHTRA SIGN VIRAMA..SAURASHTRA SIGN CANDRABINDU
        { Start: 0xA8E0,  End: 0xA8F1,  Type: AGS.Extend },                ;  Mn  [18] COMBINING DEVANAGARI DIGIT ZERO..COMBINING DEVANAGARI SIGN AVAGRAHA
        { Start: 0xA926,  End: 0xA92D,  Type: AGS.Extend },                ;  Mn   [8] KAYAH LI VOWEL UE..KAYAH LI TONE CALYA PLOPHU
        { Start: 0xA947,  End: 0xA951,  Type: AGS.Extend },                ;  Mn  [11] REJANG VOWEL SIGN I..REJANG CONSONANT SIGN R
        { Start: 0xA980,  End: 0xA982,  Type: AGS.Extend },                ;  Mn   [3] JAVANESE SIGN PANYANGGA..JAVANESE SIGN LAYAR
        { Start: 0xA9B6,  End: 0xA9B9,  Type: AGS.Extend },                ;  Mn   [4] JAVANESE VOWEL SIGN WULU..JAVANESE VOWEL SIGN SUKU MENDUT
        { Start: 0xA9BC,  End: 0xA9BD,  Type: AGS.Extend },                ;  Mn   [2] JAVANESE VOWEL SIGN PEPET..JAVANESE CONSONANT SIGN KERET
        { Start: 0xAA29,  End: 0xAA2E,  Type: AGS.Extend },                ;  Mn   [6] CHAM VOWEL SIGN AA..CHAM VOWEL SIGN OE
        { Start: 0xAA31,  End: 0xAA32,  Type: AGS.Extend },                ;  Mn   [2] CHAM VOWEL SIGN AU..CHAM VOWEL SIGN UE
        { Start: 0xAA35,  End: 0xAA36,  Type: AGS.Extend },                ;  Mn   [2] CHAM CONSONANT SIGN LA..CHAM CONSONANT SIGN WA
        { Start: 0xAAB2,  End: 0xAAB4,  Type: AGS.Extend },                ;  Mn   [3] TAI VIET VOWEL I..TAI VIET VOWEL U
        { Start: 0xAAB7,  End: 0xAAB8,  Type: AGS.Extend },                ;  Mn   [2] TAI VIET MAI KHIT..TAI VIET VOWEL IA
        { Start: 0xAABE,  End: 0xAABF,  Type: AGS.Extend },                ;  Mn   [2] TAI VIET VOWEL AM..TAI VIET TONE MAI EK
        { Start: 0xAAEC,  End: 0xAAED,  Type: AGS.Extend },                ;  Mn   [2] MEETEI MAYEK VOWEL SIGN UU..MEETEI MAYEK VOWEL SIGN AAI
        { Start: 0xFE00,  End: 0xFE0F,  Type: AGS.Extend },                ;  Mn  [16] VARIATION SELECTOR-1..VARIATION SELECTOR-16
        { Start: 0xFE20,  End: 0xFE2F,  Type: AGS.Extend },                ;  Mn  [16] COMBINING LIGATURE LEFT HALF..COMBINING CYRILLIC TITLO RIGHT HALF
        { Start: 0xFF9E,  End: 0xFF9F,  Type: AGS.Extend },                ;  Lm   [2] HALFWIDTH KATAKANA VOICED SOUND MARK..HALFWIDTH KATAKANA SEMI-VOICED SOUND MARK
        { Start: 0x10376, End: 0x1037A, Type: AGS.Extend },                ;  Mn   [5] COMBINING OLD PERMIC LETTER AN..COMBINING OLD PERMIC LETTER SII
        { Start: 0x10A01, End: 0x10A03, Type: AGS.Extend },                ;  Mn   [3] KHAROSHTHI VOWEL SIGN I..KHAROSHTHI VOWEL SIGN VOCALIC R
        { Start: 0x10A05, End: 0x10A06, Type: AGS.Extend },                ;  Mn   [2] KHAROSHTHI VOWEL SIGN E..KHAROSHTHI VOWEL SIGN O
        { Start: 0x10A0C, End: 0x10A0F, Type: AGS.Extend },                ;  Mn   [4] KHAROSHTHI VOWEL LENGTH MARK..KHAROSHTHI SIGN VISARGA
        { Start: 0x10A38, End: 0x10A3A, Type: AGS.Extend },                ;  Mn   [3] KHAROSHTHI SIGN BAR ABOVE..KHAROSHTHI SIGN DOT BELOW
        { Start: 0x10AE5, End: 0x10AE6, Type: AGS.Extend },                ;  Mn   [2] MANICHAEAN ABBREVIATION MARK ABOVE..MANICHAEAN ABBREVIATION MARK BELOW
        { Start: 0x10D24, End: 0x10D27, Type: AGS.Extend },                ;  Mn   [4] HANIFI ROHINGYA SIGN HARBAHAY..HANIFI ROHINGYA SIGN TASSI
        { Start: 0x10D69, End: 0x10D6D, Type: AGS.Extend },                ;  Mn   [5] GARAY VOWEL SIGN E..GARAY CONSONANT NASALIZATION MARK
        { Start: 0x10EAB, End: 0x10EAC, Type: AGS.Extend },                ;  Mn   [2] YEZIDI COMBINING HAMZA MARK..YEZIDI COMBINING MADDA MARK
        { Start: 0x10EFA, End: 0x10EFF, Type: AGS.Extend },                ;  Mn   [6] ARABIC DOUBLE VERTICAL BAR BELOW..ARABIC SMALL LOW WORD MADDA
        { Start: 0x10F46, End: 0x10F50, Type: AGS.Extend },                ;  Mn  [11] SOGDIAN COMBINING DOT BELOW..SOGDIAN COMBINING STROKE BELOW
        { Start: 0x10F82, End: 0x10F85, Type: AGS.Extend },                ;  Mn   [4] OLD UYGHUR COMBINING DOT ABOVE..OLD UYGHUR COMBINING TWO DOTS BELOW
        { Start: 0x11038, End: 0x11046, Type: AGS.Extend },                ;  Mn  [15] BRAHMI VOWEL SIGN AA..BRAHMI VIRAMA
        { Start: 0x11073, End: 0x11074, Type: AGS.Extend },                ;  Mn   [2] BRAHMI VOWEL SIGN OLD TAMIL SHORT E..BRAHMI VOWEL SIGN OLD TAMIL SHORT O
        { Start: 0x1107F, End: 0x11081, Type: AGS.Extend },                ;  Mn   [3] BRAHMI NUMBER JOINER..KAITHI SIGN ANUSVARA
        { Start: 0x110B3, End: 0x110B6, Type: AGS.Extend },                ;  Mn   [4] KAITHI VOWEL SIGN U..KAITHI VOWEL SIGN AI
        { Start: 0x110B9, End: 0x110BA, Type: AGS.Extend },                ;  Mn   [2] KAITHI SIGN VIRAMA..KAITHI SIGN NUKTA
        { Start: 0x11100, End: 0x11102, Type: AGS.Extend },                ;  Mn   [3] CHAKMA SIGN CANDRABINDU..CHAKMA SIGN VISARGA
        { Start: 0x11127, End: 0x1112B, Type: AGS.Extend },                ;  Mn   [5] CHAKMA VOWEL SIGN A..CHAKMA VOWEL SIGN UU
        { Start: 0x1112D, End: 0x11134, Type: AGS.Extend },                ;  Mn   [8] CHAKMA VOWEL SIGN AI..CHAKMA MAAYYAA
        { Start: 0x11180, End: 0x11181, Type: AGS.Extend },                ;  Mn   [2] SHARADA SIGN CANDRABINDU..SHARADA SIGN ANUSVARA
        { Start: 0x111B6, End: 0x111BE, Type: AGS.Extend },                ;  Mn   [9] SHARADA VOWEL SIGN U..SHARADA VOWEL SIGN O
        { Start: 0x111C9, End: 0x111CC, Type: AGS.Extend },                ;  Mn   [4] SHARADA SANDHI MARK..SHARADA EXTRA SHORT VOWEL MARK
        { Start: 0x1122F, End: 0x11231, Type: AGS.Extend },                ;  Mn   [3] KHOJKI VOWEL SIGN U..KHOJKI VOWEL SIGN AI
        { Start: 0x11236, End: 0x11237, Type: AGS.Extend },                ;  Mn   [2] KHOJKI SIGN NUKTA..KHOJKI SIGN SHADDA
        { Start: 0x112E3, End: 0x112EA, Type: AGS.Extend },                ;  Mn   [8] KHUDAWADI VOWEL SIGN U..KHUDAWADI SIGN VIRAMA
        { Start: 0x11300, End: 0x11301, Type: AGS.Extend },                ;  Mn   [2] GRANTHA SIGN COMBINING ANUSVARA ABOVE..GRANTHA SIGN CANDRABINDU
        { Start: 0x1133B, End: 0x1133C, Type: AGS.Extend },                ;  Mn   [2] COMBINING BINDU BELOW..GRANTHA SIGN NUKTA
        { Start: 0x11366, End: 0x1136C, Type: AGS.Extend },                ;  Mn   [7] COMBINING GRANTHA DIGIT ZERO..COMBINING GRANTHA DIGIT SIX
        { Start: 0x11370, End: 0x11374, Type: AGS.Extend },                ;  Mn   [5] COMBINING GRANTHA LETTER A..COMBINING GRANTHA LETTER PA
        { Start: 0x113BB, End: 0x113C0, Type: AGS.Extend },                ;  Mn   [6] TULU-TIGALARI VOWEL SIGN U..TULU-TIGALARI VOWEL SIGN VOCALIC LL
        { Start: 0x113C7, End: 0x113C9, Type: AGS.Extend },                ;  Mc   [3] TULU-TIGALARI VOWEL SIGN OO..TULU-TIGALARI AU LENGTH MARK
        { Start: 0x113E1, End: 0x113E2, Type: AGS.Extend },                ;  Mn   [2] TULU-TIGALARI VEDIC TONE SVARITA..TULU-TIGALARI VEDIC TONE ANUDATTA
        { Start: 0x11438, End: 0x1143F, Type: AGS.Extend },                ;  Mn   [8] NEWA VOWEL SIGN U..NEWA VOWEL SIGN AI
        { Start: 0x11442, End: 0x11444, Type: AGS.Extend },                ;  Mn   [3] NEWA SIGN VIRAMA..NEWA SIGN ANUSVARA
        { Start: 0x114B3, End: 0x114B8, Type: AGS.Extend },                ;  Mn   [6] TIRHUTA VOWEL SIGN U..TIRHUTA VOWEL SIGN VOCALIC LL
        { Start: 0x114BF, End: 0x114C0, Type: AGS.Extend },                ;  Mn   [2] TIRHUTA SIGN CANDRABINDU..TIRHUTA SIGN ANUSVARA
        { Start: 0x114C2, End: 0x114C3, Type: AGS.Extend },                ;  Mn   [2] TIRHUTA SIGN VIRAMA..TIRHUTA SIGN NUKTA
        { Start: 0x115B2, End: 0x115B5, Type: AGS.Extend },                ;  Mn   [4] SIDDHAM VOWEL SIGN U..SIDDHAM VOWEL SIGN VOCALIC RR
        { Start: 0x115BC, End: 0x115BD, Type: AGS.Extend },                ;  Mn   [2] SIDDHAM SIGN CANDRABINDU..SIDDHAM SIGN ANUSVARA
        { Start: 0x115BF, End: 0x115C0, Type: AGS.Extend },                ;  Mn   [2] SIDDHAM SIGN VIRAMA..SIDDHAM SIGN NUKTA
        { Start: 0x115DC, End: 0x115DD, Type: AGS.Extend },                ;  Mn   [2] SIDDHAM VOWEL SIGN ALTERNATE U..SIDDHAM VOWEL SIGN ALTERNATE UU
        { Start: 0x11633, End: 0x1163A, Type: AGS.Extend },                ;  Mn   [8] MODI VOWEL SIGN U..MODI VOWEL SIGN AI
        { Start: 0x1163F, End: 0x11640, Type: AGS.Extend },                ;  Mn   [2] MODI SIGN VIRAMA..MODI SIGN ARDHACANDRA
        { Start: 0x116B0, End: 0x116B5, Type: AGS.Extend },                ;  Mn   [6] TAKRI VOWEL SIGN U..TAKRI VOWEL SIGN AU
        { Start: 0x11722, End: 0x11725, Type: AGS.Extend },                ;  Mn   [4] AHOM VOWEL SIGN I..AHOM VOWEL SIGN UU
        { Start: 0x11727, End: 0x1172B, Type: AGS.Extend },                ;  Mn   [5] AHOM VOWEL SIGN AW..AHOM SIGN KILLER
        { Start: 0x1182F, End: 0x11837, Type: AGS.Extend },                ;  Mn   [9] DOGRA VOWEL SIGN U..DOGRA SIGN ANUSVARA
        { Start: 0x11839, End: 0x1183A, Type: AGS.Extend },                ;  Mn   [2] DOGRA SIGN VIRAMA..DOGRA SIGN NUKTA
        { Start: 0x1193B, End: 0x1193C, Type: AGS.Extend },                ;  Mn   [2] DIVES AKURU SIGN ANUSVARA..DIVES AKURU SIGN CANDRABINDU
        { Start: 0x119D4, End: 0x119D7, Type: AGS.Extend },                ;  Mn   [4] NANDINAGARI VOWEL SIGN U..NANDINAGARI VOWEL SIGN VOCALIC RR
        { Start: 0x119DA, End: 0x119DB, Type: AGS.Extend },                ;  Mn   [2] NANDINAGARI VOWEL SIGN E..NANDINAGARI VOWEL SIGN AI
        { Start: 0x11A01, End: 0x11A0A, Type: AGS.Extend },                ;  Mn  [10] ZANABAZAR SQUARE VOWEL SIGN I..ZANABAZAR SQUARE VOWEL LENGTH MARK
        { Start: 0x11A33, End: 0x11A38, Type: AGS.Extend },                ;  Mn   [6] ZANABAZAR SQUARE FINAL CONSONANT MARK..ZANABAZAR SQUARE SIGN ANUSVARA
        { Start: 0x11A3B, End: 0x11A3E, Type: AGS.Extend },                ;  Mn   [4] ZANABAZAR SQUARE CLUSTER-FINAL LETTER YA..ZANABAZAR SQUARE CLUSTER-FINAL LETTER VA
        { Start: 0x11A51, End: 0x11A56, Type: AGS.Extend },                ;  Mn   [6] SOYOMBO VOWEL SIGN I..SOYOMBO VOWEL SIGN OE
        { Start: 0x11A59, End: 0x11A5B, Type: AGS.Extend },                ;  Mn   [3] SOYOMBO VOWEL SIGN VOCALIC R..SOYOMBO VOWEL LENGTH MARK
        { Start: 0x11A8A, End: 0x11A96, Type: AGS.Extend },                ;  Mn  [13] SOYOMBO FINAL CONSONANT SIGN G..SOYOMBO SIGN ANUSVARA
        { Start: 0x11A98, End: 0x11A99, Type: AGS.Extend },                ;  Mn   [2] SOYOMBO GEMINATION MARK..SOYOMBO SUBJOINER
        { Start: 0x11B62, End: 0x11B64, Type: AGS.Extend },                ;  Mn   [3] SHARADA VOWEL SIGN UE..SHARADA VOWEL SIGN SHORT E
        { Start: 0x11C30, End: 0x11C36, Type: AGS.Extend },                ;  Mn   [7] BHAIKSUKI VOWEL SIGN I..BHAIKSUKI VOWEL SIGN VOCALIC L
        { Start: 0x11C38, End: 0x11C3D, Type: AGS.Extend },                ;  Mn   [6] BHAIKSUKI VOWEL SIGN E..BHAIKSUKI SIGN ANUSVARA
        { Start: 0x11C92, End: 0x11CA7, Type: AGS.Extend },                ;  Mn  [22] MARCHEN SUBJOINED LETTER KA..MARCHEN SUBJOINED LETTER ZA
        { Start: 0x11CAA, End: 0x11CB0, Type: AGS.Extend },                ;  Mn   [7] MARCHEN SUBJOINED LETTER RA..MARCHEN VOWEL SIGN AA
        { Start: 0x11CB2, End: 0x11CB3, Type: AGS.Extend },                ;  Mn   [2] MARCHEN VOWEL SIGN U..MARCHEN VOWEL SIGN E
        { Start: 0x11CB5, End: 0x11CB6, Type: AGS.Extend },                ;  Mn   [2] MARCHEN SIGN ANUSVARA..MARCHEN SIGN CANDRABINDU
        { Start: 0x11D31, End: 0x11D36, Type: AGS.Extend },                ;  Mn   [6] MASARAM GONDI VOWEL SIGN AA..MASARAM GONDI VOWEL SIGN VOCALIC R
        { Start: 0x11D3C, End: 0x11D3D, Type: AGS.Extend },                ;  Mn   [2] MASARAM GONDI VOWEL SIGN AI..MASARAM GONDI VOWEL SIGN O
        { Start: 0x11D3F, End: 0x11D45, Type: AGS.Extend },                ;  Mn   [7] MASARAM GONDI VOWEL SIGN AU..MASARAM GONDI VIRAMA
        { Start: 0x11D90, End: 0x11D91, Type: AGS.Extend },                ;  Mn   [2] GUNJALA GONDI VOWEL SIGN EE..GUNJALA GONDI VOWEL SIGN AI
        { Start: 0x11EF3, End: 0x11EF4, Type: AGS.Extend },                ;  Mn   [2] MAKASAR VOWEL SIGN I..MAKASAR VOWEL SIGN U
        { Start: 0x11F00, End: 0x11F01, Type: AGS.Extend },                ;  Mn   [2] KAWI SIGN CANDRABINDU..KAWI SIGN ANUSVARA
        { Start: 0x11F36, End: 0x11F3A, Type: AGS.Extend },                ;  Mn   [5] KAWI VOWEL SIGN I..KAWI VOWEL SIGN VOCALIC R
        { Start: 0x13447, End: 0x13455, Type: AGS.Extend },                ;  Mn  [15] EGYPTIAN HIEROGLYPH MODIFIER DAMAGED AT TOP START..EGYPTIAN HIEROGLYPH MODIFIER DAMAGED
        { Start: 0x1611E, End: 0x16129, Type: AGS.Extend },                ;  Mn  [12] GURUNG KHEMA VOWEL SIGN AA..GURUNG KHEMA VOWEL LENGTH MARK
        { Start: 0x1612D, End: 0x1612F, Type: AGS.Extend },                ;  Mn   [3] GURUNG KHEMA SIGN ANUSVARA..GURUNG KHEMA SIGN THOLHOMA
        { Start: 0x16AF0, End: 0x16AF4, Type: AGS.Extend },                ;  Mn   [5] BASSA VAH COMBINING HIGH TONE..BASSA VAH COMBINING HIGH-LOW TONE
        { Start: 0x16B30, End: 0x16B36, Type: AGS.Extend },                ;  Mn   [7] PAHAWH HMONG MARK CIM TUB..PAHAWH HMONG MARK CIM TAUM
        { Start: 0x16F8F, End: 0x16F92, Type: AGS.Extend },                ;  Mn   [4] MIAO TONE RIGHT..MIAO TONE BELOW
        { Start: 0x16FF0, End: 0x16FF1, Type: AGS.Extend },                ;  Mc   [2] VIETNAMESE ALTERNATE READING MARK CA..VIETNAMESE ALTERNATE READING MARK NHAY
        { Start: 0x1BC9D, End: 0x1BC9E, Type: AGS.Extend },                ;  Mn   [2] DUPLOYAN THICK LETTER SELECTOR..DUPLOYAN DOUBLE MARK
        { Start: 0x1CF00, End: 0x1CF2D, Type: AGS.Extend },                ;  Mn  [46] ZNAMENNY COMBINING MARK GORAZDO NIZKO S KRYZHEM ON LEFT..ZNAMENNY COMBINING MARK KRYZH ON LEFT
        { Start: 0x1CF30, End: 0x1CF46, Type: AGS.Extend },                ;  Mn  [23] ZNAMENNY COMBINING TONAL RANGE MARK MRACHNO..ZNAMENNY PRIZNAK MODIFIER ROG
        { Start: 0x1D165, End: 0x1D166, Type: AGS.Extend },                ;  Mc   [2] MUSICAL SYMBOL COMBINING STEM..MUSICAL SYMBOL COMBINING SPRECHGESANG STEM
        { Start: 0x1D167, End: 0x1D169, Type: AGS.Extend },                ;  Mn   [3] MUSICAL SYMBOL COMBINING TREMOLO-1..MUSICAL SYMBOL COMBINING TREMOLO-3
        { Start: 0x1D16D, End: 0x1D172, Type: AGS.Extend },                ;  Mc   [6] MUSICAL SYMBOL COMBINING AUGMENTATION DOT..MUSICAL SYMBOL COMBINING FLAG-5
        { Start: 0x1D17B, End: 0x1D182, Type: AGS.Extend },                ;  Mn   [8] MUSICAL SYMBOL COMBINING ACCENT..MUSICAL SYMBOL COMBINING LOURE
        { Start: 0x1D185, End: 0x1D18B, Type: AGS.Extend },                ;  Mn   [7] MUSICAL SYMBOL COMBINING DOIT..MUSICAL SYMBOL COMBINING TRIPLE TONGUE
        { Start: 0x1D1AA, End: 0x1D1AD, Type: AGS.Extend },                ;  Mn   [4] MUSICAL SYMBOL COMBINING DOWN BOW..MUSICAL SYMBOL COMBINING SNAP PIZZICATO
        { Start: 0x1D242, End: 0x1D244, Type: AGS.Extend },                ;  Mn   [3] COMBINING GREEK MUSICAL TRISEME..COMBINING GREEK MUSICAL PENTASEME
        { Start: 0x1DA00, End: 0x1DA36, Type: AGS.Extend },                ;  Mn  [55] SIGNWRITING HEAD RIM..SIGNWRITING AIR SUCKING IN
        { Start: 0x1DA3B, End: 0x1DA6C, Type: AGS.Extend },                ;  Mn  [50] SIGNWRITING MOUTH CLOSED NEUTRAL..SIGNWRITING EXCITEMENT
        { Start: 0x1DA9B, End: 0x1DA9F, Type: AGS.Extend },                ;  Mn   [5] SIGNWRITING FILL MODIFIER-2..SIGNWRITING FILL MODIFIER-6
        { Start: 0x1DAA1, End: 0x1DAAF, Type: AGS.Extend },                ;  Mn  [15] SIGNWRITING ROTATION MODIFIER-2..SIGNWRITING ROTATION MODIFIER-16
        { Start: 0x1E000, End: 0x1E006, Type: AGS.Extend },                ;  Mn   [7] COMBINING GLAGOLITIC LETTER AZU..COMBINING GLAGOLITIC LETTER ZHIVETE
        { Start: 0x1E008, End: 0x1E018, Type: AGS.Extend },                ;  Mn  [17] COMBINING GLAGOLITIC LETTER ZEMLJA..COMBINING GLAGOLITIC LETTER HERU
        { Start: 0x1E01B, End: 0x1E021, Type: AGS.Extend },                ;  Mn   [7] COMBINING GLAGOLITIC LETTER SHTA..COMBINING GLAGOLITIC LETTER YATI
        { Start: 0x1E023, End: 0x1E024, Type: AGS.Extend },                ;  Mn   [2] COMBINING GLAGOLITIC LETTER YU..COMBINING GLAGOLITIC LETTER SMALL YUS
        { Start: 0x1E026, End: 0x1E02A, Type: AGS.Extend },                ;  Mn   [5] COMBINING GLAGOLITIC LETTER YO..COMBINING GLAGOLITIC LETTER FITA
        { Start: 0x1E130, End: 0x1E136, Type: AGS.Extend },                ;  Mn   [7] NYIAKENG PUACHUE HMONG TONE-B..NYIAKENG PUACHUE HMONG TONE-D
        { Start: 0x1E2EC, End: 0x1E2EF, Type: AGS.Extend },                ;  Mn   [4] WANCHO TONE TUP..WANCHO TONE KOINI
        { Start: 0x1E4EC, End: 0x1E4EF, Type: AGS.Extend },                ;  Mn   [4] NAG MUNDARI SIGN MUHOR..NAG MUNDARI SIGN SUTUH
        { Start: 0x1E5EE, End: 0x1E5EF, Type: AGS.Extend },                ;  Mn   [2] OL ONAL SIGN MU..OL ONAL SIGN IKIR
        { Start: 0x1E6EE, End: 0x1E6EF, Type: AGS.Extend },                ;  Mn   [2] TAI YO SIGN AY..TAI YO SIGN ANG
        { Start: 0x1E8D0, End: 0x1E8D6, Type: AGS.Extend },                ;  Mn   [7] MENDE KIKAKUI COMBINING NUMBER TEENS..MENDE KIKAKUI COMBINING NUMBER MILLIONS
        { Start: 0x1E944, End: 0x1E94A, Type: AGS.Extend },                ;  Mn   [7] ADLAM ALIF LENGTHENER..ADLAM NUKTA
        { Start: 0x1F3FB, End: 0x1F3FF, Type: AGS.Extend },                ;  Sk   [5] EMOJI MODIFIER FITZPATRICK TYPE-1-2..EMOJI MODIFIER FITZPATRICK TYPE-6
        { Start: 0xE0020, End: 0xE007F, Type: AGS.Extend },                ;  Cf  [96] TAG SPACE..CANCEL TAG
        { Start: 0xE0100, End: 0xE01EF, Type: AGS.Extend },                ;  Mn [240] VARIATION SELECTOR-17..VARIATION SELECTOR-256
    ]
    static PrependRanges := [
        { Start: 0x0600,  End: 0x0605,  Type: AGS.Prepend },               ;  Cf   [6] ARABIC NUMBER SIGN..ARABIC NUMBER MARK ABOVE
        { Start: 0x0890,  End: 0x0891,  Type: AGS.Prepend },               ;  Cf   [2] ARABIC POUND MARK ABOVE..ARABIC PIASTRE MARK ABOVE
        { Start: 0x111C2, End: 0x111C3, Type: AGS.Prepend },               ;  Lo   [2] SHARADA SIGN JIHVAMULIYA..SHARADA SIGN UPADHMANIYA
        { Start: 0x11A84, End: 0x11A89, Type: AGS.Prepend },               ;  Lo   [6] SOYOMBO SIGN JIHVAMULIYA..SOYOMBO CLUSTER-INITIAL LETTER SA
    ]
    static SpacingMarkRanges := [
        { Start: 0x093E,  End: 0x0940,  Type: AGS.SpacingMark },           ;  Mc   [3] DEVANAGARI VOWEL SIGN AA..DEVANAGARI VOWEL SIGN II
        { Start: 0x0949,  End: 0x094C,  Type: AGS.SpacingMark },           ;  Mc   [4] DEVANAGARI VOWEL SIGN CANDRA O..DEVANAGARI VOWEL SIGN AU
        { Start: 0x094E,  End: 0x094F,  Type: AGS.SpacingMark },           ;  Mc   [2] DEVANAGARI VOWEL SIGN PRISHTHAMATRA E..DEVANAGARI VOWEL SIGN AW
        { Start: 0x0982,  End: 0x0983,  Type: AGS.SpacingMark },           ;  Mc   [2] BENGALI SIGN ANUSVARA..BENGALI SIGN VISARGA
        { Start: 0x09BF,  End: 0x09C0,  Type: AGS.SpacingMark },           ;  Mc   [2] BENGALI VOWEL SIGN I..BENGALI VOWEL SIGN II
        { Start: 0x09C7,  End: 0x09C8,  Type: AGS.SpacingMark },           ;  Mc   [2] BENGALI VOWEL SIGN E..BENGALI VOWEL SIGN AI
        { Start: 0x09CB,  End: 0x09CC,  Type: AGS.SpacingMark },           ;  Mc   [2] BENGALI VOWEL SIGN O..BENGALI VOWEL SIGN AU
        { Start: 0x0A3E,  End: 0x0A40,  Type: AGS.SpacingMark },           ;  Mc   [3] GURMUKHI VOWEL SIGN AA..GURMUKHI VOWEL SIGN II
        { Start: 0x0ABE,  End: 0x0AC0,  Type: AGS.SpacingMark },           ;  Mc   [3] GUJARATI VOWEL SIGN AA..GUJARATI VOWEL SIGN II
        { Start: 0x0ACB,  End: 0x0ACC,  Type: AGS.SpacingMark },           ;  Mc   [2] GUJARATI VOWEL SIGN O..GUJARATI VOWEL SIGN AU
        { Start: 0x0B02,  End: 0x0B03,  Type: AGS.SpacingMark },           ;  Mc   [2] ORIYA SIGN ANUSVARA..ORIYA SIGN VISARGA
        { Start: 0x0B47,  End: 0x0B48,  Type: AGS.SpacingMark },           ;  Mc   [2] ORIYA VOWEL SIGN E..ORIYA VOWEL SIGN AI
        { Start: 0x0B4B,  End: 0x0B4C,  Type: AGS.SpacingMark },           ;  Mc   [2] ORIYA VOWEL SIGN O..ORIYA VOWEL SIGN AU
        { Start: 0x0BC1,  End: 0x0BC2,  Type: AGS.SpacingMark },           ;  Mc   [2] TAMIL VOWEL SIGN U..TAMIL VOWEL SIGN UU
        { Start: 0x0BC6,  End: 0x0BC8,  Type: AGS.SpacingMark },           ;  Mc   [3] TAMIL VOWEL SIGN E..TAMIL VOWEL SIGN AI
        { Start: 0x0BCA,  End: 0x0BCC,  Type: AGS.SpacingMark },           ;  Mc   [3] TAMIL VOWEL SIGN O..TAMIL VOWEL SIGN AU
        { Start: 0x0C01,  End: 0x0C03,  Type: AGS.SpacingMark },           ;  Mc   [3] TELUGU SIGN CANDRABINDU..TELUGU SIGN VISARGA
        { Start: 0x0C41,  End: 0x0C44,  Type: AGS.SpacingMark },           ;  Mc   [4] TELUGU VOWEL SIGN U..TELUGU VOWEL SIGN VOCALIC RR
        { Start: 0x0C82,  End: 0x0C83,  Type: AGS.SpacingMark },           ;  Mc   [2] KANNADA SIGN ANUSVARA..KANNADA SIGN VISARGA
        { Start: 0x0CC3,  End: 0x0CC4,  Type: AGS.SpacingMark },           ;  Mc   [2] KANNADA VOWEL SIGN VOCALIC R..KANNADA VOWEL SIGN VOCALIC RR
        { Start: 0x0D02,  End: 0x0D03,  Type: AGS.SpacingMark },           ;  Mc   [2] MALAYALAM SIGN ANUSVARA..MALAYALAM SIGN VISARGA
        { Start: 0x0D3F,  End: 0x0D40,  Type: AGS.SpacingMark },           ;  Mc   [2] MALAYALAM VOWEL SIGN I..MALAYALAM VOWEL SIGN II
        { Start: 0x0D46,  End: 0x0D48,  Type: AGS.SpacingMark },           ;  Mc   [3] MALAYALAM VOWEL SIGN E..MALAYALAM VOWEL SIGN AI
        { Start: 0x0D4A,  End: 0x0D4C,  Type: AGS.SpacingMark },           ;  Mc   [3] MALAYALAM VOWEL SIGN O..MALAYALAM VOWEL SIGN AU
        { Start: 0x0D82,  End: 0x0D83,  Type: AGS.SpacingMark },           ;  Mc   [2] SINHALA SIGN ANUSVARAYA..SINHALA SIGN VISARGAYA
        { Start: 0x0DD0,  End: 0x0DD1,  Type: AGS.SpacingMark },           ;  Mc   [2] SINHALA VOWEL SIGN KETTI AEDA-PILLA..SINHALA VOWEL SIGN DIGA AEDA-PILLA
        { Start: 0x0DD8,  End: 0x0DDE,  Type: AGS.SpacingMark },           ;  Mc   [7] SINHALA VOWEL SIGN GAETTA-PILLA..SINHALA VOWEL SIGN KOMBUVA HAA GAYANUKITTA
        { Start: 0x0DF2,  End: 0x0DF3,  Type: AGS.SpacingMark },           ;  Mc   [2] SINHALA VOWEL SIGN DIGA GAETTA-PILLA..SINHALA VOWEL SIGN DIGA GAYANUKITTA
        { Start: 0x0F3E,  End: 0x0F3F,  Type: AGS.SpacingMark },           ;  Mc   [2] TIBETAN SIGN YAR TSHES..TIBETAN SIGN MAR TSHES
        { Start: 0x103B,  End: 0x103C,  Type: AGS.SpacingMark },           ;  Mc   [2] MYANMAR CONSONANT SIGN MEDIAL YA..MYANMAR CONSONANT SIGN MEDIAL RA
        { Start: 0x1056,  End: 0x1057,  Type: AGS.SpacingMark },           ;  Mc   [2] MYANMAR VOWEL SIGN VOCALIC R..MYANMAR VOWEL SIGN VOCALIC RR
        { Start: 0x17BE,  End: 0x17C5,  Type: AGS.SpacingMark },           ;  Mc   [8] KHMER VOWEL SIGN OE..KHMER VOWEL SIGN AU
        { Start: 0x17C7,  End: 0x17C8,  Type: AGS.SpacingMark },           ;  Mc   [2] KHMER SIGN REAHMUK..KHMER SIGN YUUKALEAPINTU
        { Start: 0x1923,  End: 0x1926,  Type: AGS.SpacingMark },           ;  Mc   [4] LIMBU VOWEL SIGN EE..LIMBU VOWEL SIGN AU
        { Start: 0x1929,  End: 0x192B,  Type: AGS.SpacingMark },           ;  Mc   [3] LIMBU SUBJOINED LETTER YA..LIMBU SUBJOINED LETTER WA
        { Start: 0x1930,  End: 0x1931,  Type: AGS.SpacingMark },           ;  Mc   [2] LIMBU SMALL LETTER KA..LIMBU SMALL LETTER NGA
        { Start: 0x1933,  End: 0x1938,  Type: AGS.SpacingMark },           ;  Mc   [6] LIMBU SMALL LETTER TA..LIMBU SMALL LETTER LA
        { Start: 0x1A19,  End: 0x1A1A,  Type: AGS.SpacingMark },           ;  Mc   [2] BUGINESE VOWEL SIGN E..BUGINESE VOWEL SIGN O
        { Start: 0x1A6D,  End: 0x1A72,  Type: AGS.SpacingMark },           ;  Mc   [6] TAI THAM VOWEL SIGN OY..TAI THAM VOWEL SIGN THAM AI
        { Start: 0x1B3E,  End: 0x1B41,  Type: AGS.SpacingMark },           ;  Mc   [4] BALINESE VOWEL SIGN TALING..BALINESE VOWEL SIGN TALING REPA TEDUNG
        { Start: 0x1BA6,  End: 0x1BA7,  Type: AGS.SpacingMark },           ;  Mc   [2] SUNDANESE VOWEL SIGN PANAELAENG..SUNDANESE VOWEL SIGN PANOLONG
        { Start: 0x1BEA,  End: 0x1BEC,  Type: AGS.SpacingMark },           ;  Mc   [3] BATAK VOWEL SIGN I..BATAK VOWEL SIGN O
        { Start: 0x1C24,  End: 0x1C2B,  Type: AGS.SpacingMark },           ;  Mc   [8] LEPCHA SUBJOINED LETTER YA..LEPCHA VOWEL SIGN UU
        { Start: 0x1C34,  End: 0x1C35,  Type: AGS.SpacingMark },           ;  Mc   [2] LEPCHA CONSONANT SIGN NYIN-DO..LEPCHA CONSONANT SIGN KANG
        { Start: 0xA823,  End: 0xA824,  Type: AGS.SpacingMark },           ;  Mc   [2] SYLOTI NAGRI VOWEL SIGN A..SYLOTI NAGRI VOWEL SIGN I
        { Start: 0xA880,  End: 0xA881,  Type: AGS.SpacingMark },           ;  Mc   [2] SAURASHTRA SIGN ANUSVARA..SAURASHTRA SIGN VISARGA
        { Start: 0xA8B4,  End: 0xA8C3,  Type: AGS.SpacingMark },           ;  Mc  [16] SAURASHTRA CONSONANT SIGN HAARU..SAURASHTRA VOWEL SIGN AU
        { Start: 0xA9B4,  End: 0xA9B5,  Type: AGS.SpacingMark },           ;  Mc   [2] JAVANESE VOWEL SIGN TARUNG..JAVANESE VOWEL SIGN TOLONG
        { Start: 0xA9BA,  End: 0xA9BB,  Type: AGS.SpacingMark },           ;  Mc   [2] JAVANESE VOWEL SIGN TALING..JAVANESE VOWEL SIGN DIRGA MURE
        { Start: 0xA9BE,  End: 0xA9BF,  Type: AGS.SpacingMark },           ;  Mc   [2] JAVANESE CONSONANT SIGN PENGKAL..JAVANESE CONSONANT SIGN CAKRA
        { Start: 0xAA2F,  End: 0xAA30,  Type: AGS.SpacingMark },           ;  Mc   [2] CHAM VOWEL SIGN O..CHAM VOWEL SIGN AI
        { Start: 0xAA33,  End: 0xAA34,  Type: AGS.SpacingMark },           ;  Mc   [2] CHAM CONSONANT SIGN YA..CHAM CONSONANT SIGN RA
        { Start: 0xAAEE,  End: 0xAAEF,  Type: AGS.SpacingMark },           ;  Mc   [2] MEETEI MAYEK VOWEL SIGN AU..MEETEI MAYEK VOWEL SIGN AAU
        { Start: 0xABE3,  End: 0xABE4,  Type: AGS.SpacingMark },           ;  Mc   [2] MEETEI MAYEK VOWEL SIGN ONAP..MEETEI MAYEK VOWEL SIGN INAP
        { Start: 0xABE6,  End: 0xABE7,  Type: AGS.SpacingMark },           ;  Mc   [2] MEETEI MAYEK VOWEL SIGN YENAP..MEETEI MAYEK VOWEL SIGN SOUNAP
        { Start: 0xABE9,  End: 0xABEA,  Type: AGS.SpacingMark },           ;  Mc   [2] MEETEI MAYEK VOWEL SIGN CHEINAP..MEETEI MAYEK VOWEL SIGN NUNG
        { Start: 0x110B0, End: 0x110B2, Type: AGS.SpacingMark },           ;  Mc   [3] KAITHI VOWEL SIGN AA..KAITHI VOWEL SIGN II
        { Start: 0x110B7, End: 0x110B8, Type: AGS.SpacingMark },           ;  Mc   [2] KAITHI VOWEL SIGN O..KAITHI VOWEL SIGN AU
        { Start: 0x11145, End: 0x11146, Type: AGS.SpacingMark },           ;  Mc   [2] CHAKMA VOWEL SIGN AA..CHAKMA VOWEL SIGN EI
        { Start: 0x111B3, End: 0x111B5, Type: AGS.SpacingMark },           ;  Mc   [3] SHARADA VOWEL SIGN AA..SHARADA VOWEL SIGN II
        { Start: 0x1122C, End: 0x1122E, Type: AGS.SpacingMark },           ;  Mc   [3] KHOJKI VOWEL SIGN AA..KHOJKI VOWEL SIGN II
        { Start: 0x11232, End: 0x11233, Type: AGS.SpacingMark },           ;  Mc   [2] KHOJKI VOWEL SIGN O..KHOJKI VOWEL SIGN AU
        { Start: 0x112E0, End: 0x112E2, Type: AGS.SpacingMark },           ;  Mc   [3] KHUDAWADI VOWEL SIGN AA..KHUDAWADI VOWEL SIGN II
        { Start: 0x11302, End: 0x11303, Type: AGS.SpacingMark },           ;  Mc   [2] GRANTHA SIGN ANUSVARA..GRANTHA SIGN VISARGA
        { Start: 0x11341, End: 0x11344, Type: AGS.SpacingMark },           ;  Mc   [4] GRANTHA VOWEL SIGN U..GRANTHA VOWEL SIGN VOCALIC RR
        { Start: 0x11347, End: 0x11348, Type: AGS.SpacingMark },           ;  Mc   [2] GRANTHA VOWEL SIGN EE..GRANTHA VOWEL SIGN AI
        { Start: 0x1134B, End: 0x1134C, Type: AGS.SpacingMark },           ;  Mc   [2] GRANTHA VOWEL SIGN OO..GRANTHA VOWEL SIGN AU
        { Start: 0x11362, End: 0x11363, Type: AGS.SpacingMark },           ;  Mc   [2] GRANTHA VOWEL SIGN VOCALIC L..GRANTHA VOWEL SIGN VOCALIC LL
        { Start: 0x113B9, End: 0x113BA, Type: AGS.SpacingMark },           ;  Mc   [2] TULU-TIGALARI VOWEL SIGN I..TULU-TIGALARI VOWEL SIGN II
        { Start: 0x113CC, End: 0x113CD, Type: AGS.SpacingMark },           ;  Mc   [2] TULU-TIGALARI SIGN ANUSVARA..TULU-TIGALARI SIGN VISARGA
        { Start: 0x11435, End: 0x11437, Type: AGS.SpacingMark },           ;  Mc   [3] NEWA VOWEL SIGN AA..NEWA VOWEL SIGN II
        { Start: 0x11440, End: 0x11441, Type: AGS.SpacingMark },           ;  Mc   [2] NEWA VOWEL SIGN O..NEWA VOWEL SIGN AU
        { Start: 0x114B1, End: 0x114B2, Type: AGS.SpacingMark },           ;  Mc   [2] TIRHUTA VOWEL SIGN I..TIRHUTA VOWEL SIGN II
        { Start: 0x114BB, End: 0x114BC, Type: AGS.SpacingMark },           ;  Mc   [2] TIRHUTA VOWEL SIGN AI..TIRHUTA VOWEL SIGN O
        { Start: 0x115B0, End: 0x115B1, Type: AGS.SpacingMark },           ;  Mc   [2] SIDDHAM VOWEL SIGN I..SIDDHAM VOWEL SIGN II
        { Start: 0x115B8, End: 0x115BB, Type: AGS.SpacingMark },           ;  Mc   [4] SIDDHAM VOWEL SIGN E..SIDDHAM VOWEL SIGN AU
        { Start: 0x11630, End: 0x11632, Type: AGS.SpacingMark },           ;  Mc   [3] MODI VOWEL SIGN AA..MODI VOWEL SIGN II
        { Start: 0x1163B, End: 0x1163C, Type: AGS.SpacingMark },           ;  Mc   [2] MODI VOWEL SIGN O..MODI VOWEL SIGN AU
        { Start: 0x116AE, End: 0x116AF, Type: AGS.SpacingMark },           ;  Mc   [2] TAKRI VOWEL SIGN I..TAKRI VOWEL SIGN II
        { Start: 0x1182C, End: 0x1182E, Type: AGS.SpacingMark },           ;  Mc   [3] DOGRA VOWEL SIGN AA..DOGRA VOWEL SIGN II
        { Start: 0x11931, End: 0x11935, Type: AGS.SpacingMark },           ;  Mc   [5] DIVES AKURU VOWEL SIGN I..DIVES AKURU VOWEL SIGN E
        { Start: 0x11937, End: 0x11938, Type: AGS.SpacingMark },           ;  Mc   [2] DIVES AKURU VOWEL SIGN AI..DIVES AKURU VOWEL SIGN O
        { Start: 0x119D1, End: 0x119D3, Type: AGS.SpacingMark },           ;  Mc   [3] NANDINAGARI VOWEL SIGN AA..NANDINAGARI VOWEL SIGN II
        { Start: 0x119DC, End: 0x119DF, Type: AGS.SpacingMark },           ;  Mc   [4] NANDINAGARI VOWEL SIGN O..NANDINAGARI SIGN VISARGA
        { Start: 0x11A57, End: 0x11A58, Type: AGS.SpacingMark },           ;  Mc   [2] SOYOMBO VOWEL SIGN AI..SOYOMBO VOWEL SIGN AU
        { Start: 0x11D8A, End: 0x11D8E, Type: AGS.SpacingMark },           ;  Mc   [5] GUNJALA GONDI VOWEL SIGN AA..GUNJALA GONDI VOWEL SIGN UU
        { Start: 0x11D93, End: 0x11D94, Type: AGS.SpacingMark },           ;  Mc   [2] GUNJALA GONDI VOWEL SIGN OO..GUNJALA GONDI VOWEL SIGN AU
        { Start: 0x11EF5, End: 0x11EF6, Type: AGS.SpacingMark },           ;  Mc   [2] MAKASAR VOWEL SIGN E..MAKASAR VOWEL SIGN O
        { Start: 0x11F34, End: 0x11F35, Type: AGS.SpacingMark },           ;  Mc   [2] KAWI VOWEL SIGN AA..KAWI VOWEL SIGN ALTERNATE AA
        { Start: 0x11F3E, End: 0x11F3F, Type: AGS.SpacingMark },           ;  Mc   [2] KAWI VOWEL SIGN E..KAWI VOWEL SIGN AI
        { Start: 0x1612A, End: 0x1612C, Type: AGS.SpacingMark },           ;  Mc   [3] GURUNG KHEMA CONSONANT SIGN MEDIAL YA..GURUNG KHEMA CONSONANT SIGN MEDIAL HA
        { Start: 0x16F51, End: 0x16F87, Type: AGS.SpacingMark },           ;  Mc  [55] MIAO SIGN ASPIRATION..MIAO VOWEL SIGN UI
    ]
    static LRanges := [
        { Start: 0x1100,  End: 0x115F,  Type: AGS.L },                     ;  Lo  [96] HANGUL CHOSEONG KIYEOK..HANGUL CHOSEONG FILLER
        { Start: 0xA960,  End: 0xA97C,  Type: AGS.L },                     ;  Lo  [29] HANGUL CHOSEONG TIKEUT-MIEUM..HANGUL CHOSEONG SSANGYEORINHIEUH
    ]
    static VRanges := [
        { Start: 0x1160,  End: 0x11A7,  Type: AGS.V },                     ;  Lo  [72] HANGUL JUNGSEONG FILLER..HANGUL JUNGSEONG O-YAE
        { Start: 0xD7B0,  End: 0xD7C6,  Type: AGS.V },                     ;  Lo  [23] HANGUL JUNGSEONG O-YEO..HANGUL JUNGSEONG ARAEA-E
        { Start: 0x16D67, End: 0x16D6A, Type: AGS.V },                     ;  Lo   [4] KIRAT RAI VOWEL SIGN E..KIRAT RAI VOWEL SIGN AU
    ]
    static TRanges := [
        { Start: 0x11A8,  End: 0x11FF,  Type: AGS.T },                     ;  Lo  [88] HANGUL JONGSEONG KIYEOK..HANGUL JONGSEONG SSANGNIEUN
        { Start: 0xD7CB,  End: 0xD7FB,  Type: AGS.T },                     ;  Lo  [49] HANGUL JONGSEONG NIEUN-RIEUL..HANGUL JONGSEONG PHIEUPH-THIEUTH
    ]
    static Extended_PictographicRanges := [
        { Start: 0x2194,  End: 0x2199,  Type: AGS.Extended_Pictographic }, ; E0.6   [6] (↔️..↙️)    left-right arrow..down-left arrow
        { Start: 0x21A9,  End: 0x21AA,  Type: AGS.Extended_Pictographic }, ; E0.6   [2] (↩️..↪️)    right arrow curving left..left arrow curving right
        { Start: 0x231A,  End: 0x231B,  Type: AGS.Extended_Pictographic }, ; E0.6   [2] (⌚..⌛)    watch..hourglass done
        { Start: 0x23E9,  End: 0x23EC,  Type: AGS.Extended_Pictographic }, ; E0.6   [4] (⏩..⏬)    fast-forward button..fast down button
        { Start: 0x23ED,  End: 0x23EE,  Type: AGS.Extended_Pictographic }, ; E0.7   [2] (⏭️..⏮️)    next track button..last track button
        { Start: 0x23F1,  End: 0x23F2,  Type: AGS.Extended_Pictographic }, ; E1.0   [2] (⏱️..⏲️)    stopwatch..timer clock
        { Start: 0x23F8,  End: 0x23FA,  Type: AGS.Extended_Pictographic }, ; E0.7   [3] (⏸️..⏺️)    pause button..record button
        { Start: 0x25AA,  End: 0x25AB,  Type: AGS.Extended_Pictographic }, ; E0.6   [2] (▪️..▫️)    black small square..white small square
        { Start: 0x25FB,  End: 0x25FE,  Type: AGS.Extended_Pictographic }, ; E0.6   [4] (◻️..◾)    white medium square..black medium-small square
        { Start: 0x2600,  End: 0x2601,  Type: AGS.Extended_Pictographic }, ; E0.6   [2] (☀️..☁️)    sun..cloud
        { Start: 0x2602,  End: 0x2603,  Type: AGS.Extended_Pictographic }, ; E0.7   [2] (☂️..☃️)    umbrella..snowman
        { Start: 0x2614,  End: 0x2615,  Type: AGS.Extended_Pictographic }, ; E0.6   [2] (☔..☕)    umbrella with rain drops..hot beverage
        { Start: 0x2622,  End: 0x2623,  Type: AGS.Extended_Pictographic }, ; E1.0   [2] (☢️..☣️)    radioactive..biohazard
        { Start: 0x2638,  End: 0x2639,  Type: AGS.Extended_Pictographic }, ; E0.7   [2] (☸️..☹️)    wheel of dharma..frowning face
        { Start: 0x2648,  End: 0x2653,  Type: AGS.Extended_Pictographic }, ; E0.6  [12] (♈..♓)    Aries..Pisces
        { Start: 0x2665,  End: 0x2666,  Type: AGS.Extended_Pictographic }, ; E0.6   [2] (♥️..♦️)    heart suit..diamond suit
        { Start: 0x2696,  End: 0x2697,  Type: AGS.Extended_Pictographic }, ; E1.0   [2] (⚖️..⚗️)    balance scale..alembic
        { Start: 0x269B,  End: 0x269C,  Type: AGS.Extended_Pictographic }, ; E1.0   [2] (⚛️..⚜️)    atom symbol..fleur-de-lis
        { Start: 0x26A0,  End: 0x26A1,  Type: AGS.Extended_Pictographic }, ; E0.6   [2] (⚠️..⚡)    warning..high voltage
        { Start: 0x26AA,  End: 0x26AB,  Type: AGS.Extended_Pictographic }, ; E0.6   [2] (⚪..⚫)    white circle..black circle
        { Start: 0x26B0,  End: 0x26B1,  Type: AGS.Extended_Pictographic }, ; E1.0   [2] (⚰️..⚱️)    coffin..funeral urn
        { Start: 0x26BD,  End: 0x26BE,  Type: AGS.Extended_Pictographic }, ; E0.6   [2] (⚽..⚾)    soccer ball..baseball
        { Start: 0x26C4,  End: 0x26C5,  Type: AGS.Extended_Pictographic }, ; E0.6   [2] (⛄..⛅)    snowman without snow..sun behind cloud
        { Start: 0x26F0,  End: 0x26F1,  Type: AGS.Extended_Pictographic }, ; E0.7   [2] (⛰️..⛱️)    mountain..umbrella on ground
        { Start: 0x26F2,  End: 0x26F3,  Type: AGS.Extended_Pictographic }, ; E0.6   [2] (⛲..⛳)    fountain..flag in hole
        { Start: 0x26F7,  End: 0x26F9,  Type: AGS.Extended_Pictographic }, ; E0.7   [3] (⛷️..⛹️)    skier..person bouncing ball
        { Start: 0x2708,  End: 0x270C,  Type: AGS.Extended_Pictographic }, ; E0.6   [5] (✈️..✌️)    airplane..victory hand
        { Start: 0x2733,  End: 0x2734,  Type: AGS.Extended_Pictographic }, ; E0.6   [2] (✳️..✴️)    eight-spoked asterisk..eight-pointed star
        { Start: 0x2753,  End: 0x2755,  Type: AGS.Extended_Pictographic }, ; E0.6   [3] (❓..❕)    red question mark..white exclamation mark
        { Start: 0x2795,  End: 0x2797,  Type: AGS.Extended_Pictographic }, ; E0.6   [3] (➕..➗)    plus..divide
        { Start: 0x2934,  End: 0x2935,  Type: AGS.Extended_Pictographic }, ; E0.6   [2] (⤴️..⤵️)    right arrow curving up..right arrow curving down
        { Start: 0x2B05,  End: 0x2B07,  Type: AGS.Extended_Pictographic }, ; E0.6   [3] (⬅️..⬇️)    left arrow..down arrow
        { Start: 0x2B1B,  End: 0x2B1C,  Type: AGS.Extended_Pictographic }, ; E0.6   [2] (⬛..⬜)    black large square..white large square
        { Start: 0x1F02C, End: 0x1F02F, Type: AGS.Extended_Pictographic }, ; E0.0   [4] (🀬..🀯)    <reserved-1F02C>..<reserved-1F02F>
        { Start: 0x1F094, End: 0x1F09F, Type: AGS.Extended_Pictographic }, ; E0.0  [12] (🂔..🂟)    <reserved-1F094>..<reserved-1F09F>
        { Start: 0x1F0AF, End: 0x1F0B0, Type: AGS.Extended_Pictographic }, ; E0.0   [2] (🂯..🂰)    <reserved-1F0AF>..<reserved-1F0B0>
        { Start: 0x1F0F6, End: 0x1F0FF, Type: AGS.Extended_Pictographic }, ; E0.0  [10] (🃶..🃿)    <reserved-1F0F6>..<reserved-1F0FF>
        { Start: 0x1F170, End: 0x1F171, Type: AGS.Extended_Pictographic }, ; E0.6   [2] (🅰️..🅱️)    A button (blood type)..B button (blood type)
        { Start: 0x1F17E, End: 0x1F17F, Type: AGS.Extended_Pictographic }, ; E0.6   [2] (🅾️..🅿️)    O button (blood type)..P button
        { Start: 0x1F191, End: 0x1F19A, Type: AGS.Extended_Pictographic }, ; E0.6  [10] (🆑..🆚)    CL button..VS button
        { Start: 0x1F1AE, End: 0x1F1E5, Type: AGS.Extended_Pictographic }, ; E0.0  [56] (🆮..🇥)    <reserved-1F1AE>..<reserved-1F1E5>
        { Start: 0x1F201, End: 0x1F202, Type: AGS.Extended_Pictographic }, ; E0.6   [2] (🈁..🈂️)    Japanese “here” button..Japanese “service charge” button
        { Start: 0x1F203, End: 0x1F20F, Type: AGS.Extended_Pictographic }, ; E0.0  [13] (🈃..🈏)    <reserved-1F203>..<reserved-1F20F>
        { Start: 0x1F232, End: 0x1F23A, Type: AGS.Extended_Pictographic }, ; E0.6   [9] (🈲..🈺)    Japanese “prohibited” button..Japanese “open for business” button
        { Start: 0x1F23C, End: 0x1F23F, Type: AGS.Extended_Pictographic }, ; E0.0   [4] (🈼..🈿)    <reserved-1F23C>..<reserved-1F23F>
        { Start: 0x1F249, End: 0x1F24F, Type: AGS.Extended_Pictographic }, ; E0.0   [7] (🉉..🉏)    <reserved-1F249>..<reserved-1F24F>
        { Start: 0x1F250, End: 0x1F251, Type: AGS.Extended_Pictographic }, ; E0.6   [2] (🉐..🉑)    Japanese “bargain” button..Japanese “acceptable” button
        { Start: 0x1F252, End: 0x1F25F, Type: AGS.Extended_Pictographic }, ; E0.0  [14] (🉒..🉟)    <reserved-1F252>..<reserved-1F25F>
        { Start: 0x1F266, End: 0x1F2FF, Type: AGS.Extended_Pictographic }, ; E0.0 [154] (🉦..🋿)    <reserved-1F266>..<reserved-1F2FF>
        { Start: 0x1F300, End: 0x1F30C, Type: AGS.Extended_Pictographic }, ; E0.6  [13] (🌀..🌌)    cyclone..milky way
        { Start: 0x1F30D, End: 0x1F30E, Type: AGS.Extended_Pictographic }, ; E0.7   [2] (🌍..🌎)    globe showing Europe-Africa..globe showing Americas
        { Start: 0x1F313, End: 0x1F315, Type: AGS.Extended_Pictographic }, ; E0.6   [3] (🌓..🌕)    first quarter moon..full moon
        { Start: 0x1F316, End: 0x1F318, Type: AGS.Extended_Pictographic }, ; E1.0   [3] (🌖..🌘)    waning gibbous moon..waning crescent moon
        { Start: 0x1F31D, End: 0x1F31E, Type: AGS.Extended_Pictographic }, ; E1.0   [2] (🌝..🌞)    full moon face..sun with face
        { Start: 0x1F31F, End: 0x1F320, Type: AGS.Extended_Pictographic }, ; E0.6   [2] (🌟..🌠)    glowing star..shooting star
        { Start: 0x1F324, End: 0x1F32C, Type: AGS.Extended_Pictographic }, ; E0.7   [9] (🌤️..🌬️)    sun behind small cloud..wind face
        { Start: 0x1F32D, End: 0x1F32F, Type: AGS.Extended_Pictographic }, ; E1.0   [3] (🌭..🌯)    hot dog..burrito
        { Start: 0x1F330, End: 0x1F331, Type: AGS.Extended_Pictographic }, ; E0.6   [2] (🌰..🌱)    chestnut..seedling
        { Start: 0x1F332, End: 0x1F333, Type: AGS.Extended_Pictographic }, ; E1.0   [2] (🌲..🌳)    evergreen tree..deciduous tree
        { Start: 0x1F334, End: 0x1F335, Type: AGS.Extended_Pictographic }, ; E0.6   [2] (🌴..🌵)    palm tree..cactus
        { Start: 0x1F337, End: 0x1F34A, Type: AGS.Extended_Pictographic }, ; E0.6  [20] (🌷..🍊)    tulip..tangerine
        { Start: 0x1F34C, End: 0x1F34F, Type: AGS.Extended_Pictographic }, ; E0.6   [4] (🍌..🍏)    banana..green apple
        { Start: 0x1F351, End: 0x1F37B, Type: AGS.Extended_Pictographic }, ; E0.6  [43] (🍑..🍻)    peach..clinking beer mugs
        { Start: 0x1F37E, End: 0x1F37F, Type: AGS.Extended_Pictographic }, ; E1.0   [2] (🍾..🍿)    bottle with popping cork..popcorn
        { Start: 0x1F380, End: 0x1F393, Type: AGS.Extended_Pictographic }, ; E0.6  [20] (🎀..🎓)    ribbon..graduation cap
        { Start: 0x1F396, End: 0x1F397, Type: AGS.Extended_Pictographic }, ; E0.7   [2] (🎖️..🎗️)    military medal..reminder ribbon
        { Start: 0x1F399, End: 0x1F39B, Type: AGS.Extended_Pictographic }, ; E0.7   [3] (🎙️..🎛️)    studio microphone..control knobs
        { Start: 0x1F39E, End: 0x1F39F, Type: AGS.Extended_Pictographic }, ; E0.7   [2] (🎞️..🎟️)    film frames..admission tickets
        { Start: 0x1F3A0, End: 0x1F3C4, Type: AGS.Extended_Pictographic }, ; E0.6  [37] (🎠..🏄)    carousel horse..person surfing
        { Start: 0x1F3CB, End: 0x1F3CE, Type: AGS.Extended_Pictographic }, ; E0.7   [4] (🏋️..🏎️)    person lifting weights..racing car
        { Start: 0x1F3CF, End: 0x1F3D3, Type: AGS.Extended_Pictographic }, ; E1.0   [5] (🏏..🏓)    cricket game..ping pong
        { Start: 0x1F3D4, End: 0x1F3DF, Type: AGS.Extended_Pictographic }, ; E0.7  [12] (🏔️..🏟️)    snow-capped mountain..stadium
        { Start: 0x1F3E0, End: 0x1F3E3, Type: AGS.Extended_Pictographic }, ; E0.6   [4] (🏠..🏣)    house..Japanese post office
        { Start: 0x1F3E5, End: 0x1F3F0, Type: AGS.Extended_Pictographic }, ; E0.6  [12] (🏥..🏰)    hospital..castle
        { Start: 0x1F3F8, End: 0x1F3FA, Type: AGS.Extended_Pictographic }, ; E1.0   [3] (🏸..🏺)    badminton..amphora
        { Start: 0x1F400, End: 0x1F407, Type: AGS.Extended_Pictographic }, ; E1.0   [8] (🐀..🐇)    rat..rabbit
        { Start: 0x1F409, End: 0x1F40B, Type: AGS.Extended_Pictographic }, ; E1.0   [3] (🐉..🐋)    dragon..whale
        { Start: 0x1F40C, End: 0x1F40E, Type: AGS.Extended_Pictographic }, ; E0.6   [3] (🐌..🐎)    snail..horse
        { Start: 0x1F40F, End: 0x1F410, Type: AGS.Extended_Pictographic }, ; E1.0   [2] (🐏..🐐)    ram..goat
        { Start: 0x1F411, End: 0x1F412, Type: AGS.Extended_Pictographic }, ; E0.6   [2] (🐑..🐒)    ewe..monkey
        { Start: 0x1F417, End: 0x1F429, Type: AGS.Extended_Pictographic }, ; E0.6  [19] (🐗..🐩)    boar..poodle
        { Start: 0x1F42B, End: 0x1F43E, Type: AGS.Extended_Pictographic }, ; E0.6  [20] (🐫..🐾)    two-hump camel..paw prints
        { Start: 0x1F442, End: 0x1F464, Type: AGS.Extended_Pictographic }, ; E0.6  [35] (👂..👤)    ear..bust in silhouette
        { Start: 0x1F466, End: 0x1F46B, Type: AGS.Extended_Pictographic }, ; E0.6   [6] (👦..👫)    boy..woman and man holding hands
        { Start: 0x1F46C, End: 0x1F46D, Type: AGS.Extended_Pictographic }, ; E1.0   [2] (👬..👭)    men holding hands..women holding hands
        { Start: 0x1F46E, End: 0x1F4AC, Type: AGS.Extended_Pictographic }, ; E0.6  [63] (👮..💬)    police officer..speech balloon
        { Start: 0x1F4AE, End: 0x1F4B5, Type: AGS.Extended_Pictographic }, ; E0.6   [8] (💮..💵)    white flower..dollar banknote
        { Start: 0x1F4B6, End: 0x1F4B7, Type: AGS.Extended_Pictographic }, ; E1.0   [2] (💶..💷)    euro banknote..pound banknote
        { Start: 0x1F4B8, End: 0x1F4EB, Type: AGS.Extended_Pictographic }, ; E0.6  [52] (💸..📫)    money with wings..closed mailbox with raised flag
        { Start: 0x1F4EC, End: 0x1F4ED, Type: AGS.Extended_Pictographic }, ; E0.7   [2] (📬..📭)    open mailbox with raised flag..open mailbox with lowered flag
        { Start: 0x1F4F0, End: 0x1F4F4, Type: AGS.Extended_Pictographic }, ; E0.6   [5] (📰..📴)    newspaper..mobile phone off
        { Start: 0x1F4F6, End: 0x1F4F7, Type: AGS.Extended_Pictographic }, ; E0.6   [2] (📶..📷)    antenna bars..camera
        { Start: 0x1F4F9, End: 0x1F4FC, Type: AGS.Extended_Pictographic }, ; E0.6   [4] (📹..📼)    video camera..videocassette
        { Start: 0x1F4FF, End: 0x1F502, Type: AGS.Extended_Pictographic }, ; E1.0   [4] (📿..🔂)    prayer beads..repeat single button
        { Start: 0x1F504, End: 0x1F507, Type: AGS.Extended_Pictographic }, ; E1.0   [4] (🔄..🔇)    counterclockwise arrows button..muted speaker
        { Start: 0x1F50A, End: 0x1F514, Type: AGS.Extended_Pictographic }, ; E0.6  [11] (🔊..🔔)    speaker high volume..bell
        { Start: 0x1F516, End: 0x1F52B, Type: AGS.Extended_Pictographic }, ; E0.6  [22] (🔖..🔫)    bookmark..water pistol
        { Start: 0x1F52C, End: 0x1F52D, Type: AGS.Extended_Pictographic }, ; E1.0   [2] (🔬..🔭)    microscope..telescope
        { Start: 0x1F52E, End: 0x1F53D, Type: AGS.Extended_Pictographic }, ; E0.6  [16] (🔮..🔽)    crystal ball..downwards button
        { Start: 0x1F549, End: 0x1F54A, Type: AGS.Extended_Pictographic }, ; E0.7   [2] (🕉️..🕊️)    om..dove
        { Start: 0x1F54B, End: 0x1F54E, Type: AGS.Extended_Pictographic }, ; E1.0   [4] (🕋..🕎)    kaaba..menorah
        { Start: 0x1F550, End: 0x1F55B, Type: AGS.Extended_Pictographic }, ; E0.6  [12] (🕐..🕛)    one o’clock..twelve o’clock
        { Start: 0x1F55C, End: 0x1F567, Type: AGS.Extended_Pictographic }, ; E0.7  [12] (🕜..🕧)    one-thirty..twelve-thirty
        { Start: 0x1F56F, End: 0x1F570, Type: AGS.Extended_Pictographic }, ; E0.7   [2] (🕯️..🕰️)    candle..mantelpiece clock
        { Start: 0x1F573, End: 0x1F579, Type: AGS.Extended_Pictographic }, ; E0.7   [7] (🕳️..🕹️)    hole..joystick
        { Start: 0x1F58A, End: 0x1F58D, Type: AGS.Extended_Pictographic }, ; E0.7   [4] (🖊️..🖍️)    pen..crayon
        { Start: 0x1F595, End: 0x1F596, Type: AGS.Extended_Pictographic }, ; E1.0   [2] (🖕..🖖)    middle finger..vulcan salute
        { Start: 0x1F5B1, End: 0x1F5B2, Type: AGS.Extended_Pictographic }, ; E0.7   [2] (🖱️..🖲️)    computer mouse..trackball
        { Start: 0x1F5C2, End: 0x1F5C4, Type: AGS.Extended_Pictographic }, ; E0.7   [3] (🗂️..🗄️)    card index dividers..file cabinet
        { Start: 0x1F5D1, End: 0x1F5D3, Type: AGS.Extended_Pictographic }, ; E0.7   [3] (🗑️..🗓️)    wastebasket..spiral calendar
        { Start: 0x1F5DC, End: 0x1F5DE, Type: AGS.Extended_Pictographic }, ; E0.7   [3] (🗜️..🗞️)    clamp..rolled-up newspaper
        { Start: 0x1F5FB, End: 0x1F5FF, Type: AGS.Extended_Pictographic }, ; E0.6   [5] (🗻..🗿)    mount fuji..moai
        { Start: 0x1F601, End: 0x1F606, Type: AGS.Extended_Pictographic }, ; E0.6   [6] (😁..😆)    beaming face with smiling eyes..grinning squinting face
        { Start: 0x1F607, End: 0x1F608, Type: AGS.Extended_Pictographic }, ; E1.0   [2] (😇..😈)    smiling face with halo..smiling face with horns
        { Start: 0x1F609, End: 0x1F60D, Type: AGS.Extended_Pictographic }, ; E0.6   [5] (😉..😍)    winking face..smiling face with heart-eyes
        { Start: 0x1F612, End: 0x1F614, Type: AGS.Extended_Pictographic }, ; E0.6   [3] (😒..😔)    unamused face..pensive face
        { Start: 0x1F61C, End: 0x1F61E, Type: AGS.Extended_Pictographic }, ; E0.6   [3] (😜..😞)    winking face with tongue..disappointed face
        { Start: 0x1F620, End: 0x1F625, Type: AGS.Extended_Pictographic }, ; E0.6   [6] (😠..😥)    angry face..sad but relieved face
        { Start: 0x1F626, End: 0x1F627, Type: AGS.Extended_Pictographic }, ; E1.0   [2] (😦..😧)    frowning face with open mouth..anguished face
        { Start: 0x1F628, End: 0x1F62B, Type: AGS.Extended_Pictographic }, ; E0.6   [4] (😨..😫)    fearful face..tired face
        { Start: 0x1F62E, End: 0x1F62F, Type: AGS.Extended_Pictographic }, ; E1.0   [2] (😮..😯)    face with open mouth..hushed face
        { Start: 0x1F630, End: 0x1F633, Type: AGS.Extended_Pictographic }, ; E0.6   [4] (😰..😳)    anxious face with sweat..flushed face
        { Start: 0x1F637, End: 0x1F640, Type: AGS.Extended_Pictographic }, ; E0.6  [10] (😷..🙀)    face with medical mask..weary cat
        { Start: 0x1F641, End: 0x1F644, Type: AGS.Extended_Pictographic }, ; E1.0   [4] (🙁..🙄)    slightly frowning face..face with rolling eyes
        { Start: 0x1F645, End: 0x1F64F, Type: AGS.Extended_Pictographic }, ; E0.6  [11] (🙅..🙏)    person gesturing NO..folded hands
        { Start: 0x1F681, End: 0x1F682, Type: AGS.Extended_Pictographic }, ; E1.0   [2] (🚁..🚂)    helicopter..locomotive
        { Start: 0x1F683, End: 0x1F685, Type: AGS.Extended_Pictographic }, ; E0.6   [3] (🚃..🚅)    railway car..bullet train
        { Start: 0x1F68A, End: 0x1F68B, Type: AGS.Extended_Pictographic }, ; E1.0   [2] (🚊..🚋)    tram..tram car
        { Start: 0x1F691, End: 0x1F693, Type: AGS.Extended_Pictographic }, ; E0.6   [3] (🚑..🚓)    ambulance..police car
        { Start: 0x1F699, End: 0x1F69A, Type: AGS.Extended_Pictographic }, ; E0.6   [2] (🚙..🚚)    sport utility vehicle..delivery truck
        { Start: 0x1F69B, End: 0x1F6A1, Type: AGS.Extended_Pictographic }, ; E1.0   [7] (🚛..🚡)    articulated lorry..aerial tramway
        { Start: 0x1F6A4, End: 0x1F6A5, Type: AGS.Extended_Pictographic }, ; E0.6   [2] (🚤..🚥)    speedboat..horizontal traffic light
        { Start: 0x1F6A7, End: 0x1F6AD, Type: AGS.Extended_Pictographic }, ; E0.6   [7] (🚧..🚭)    construction..no smoking
        { Start: 0x1F6AE, End: 0x1F6B1, Type: AGS.Extended_Pictographic }, ; E1.0   [4] (🚮..🚱)    litter in bin sign..non-potable water
        { Start: 0x1F6B3, End: 0x1F6B5, Type: AGS.Extended_Pictographic }, ; E1.0   [3] (🚳..🚵)    no bicycles..person mountain biking
        { Start: 0x1F6B7, End: 0x1F6B8, Type: AGS.Extended_Pictographic }, ; E1.0   [2] (🚷..🚸)    no pedestrians..children crossing
        { Start: 0x1F6B9, End: 0x1F6BE, Type: AGS.Extended_Pictographic }, ; E0.6   [6] (🚹..🚾)    men’s room..water closet
        { Start: 0x1F6C1, End: 0x1F6C5, Type: AGS.Extended_Pictographic }, ; E1.0   [5] (🛁..🛅)    bathtub..left luggage
        { Start: 0x1F6CD, End: 0x1F6CF, Type: AGS.Extended_Pictographic }, ; E0.7   [3] (🛍️..🛏️)    shopping bags..bed
        { Start: 0x1F6D1, End: 0x1F6D2, Type: AGS.Extended_Pictographic }, ; E3.0   [2] (🛑..🛒)    stop sign..shopping cart
        { Start: 0x1F6D6, End: 0x1F6D7, Type: AGS.Extended_Pictographic }, ; E13.0  [2] (🛖..🛗)    hut..elevator
        { Start: 0x1F6D9, End: 0x1F6DB, Type: AGS.Extended_Pictographic }, ; E0.0   [3] (🛙..🛛)    <reserved-1F6D9>..<reserved-1F6DB>
        { Start: 0x1F6DD, End: 0x1F6DF, Type: AGS.Extended_Pictographic }, ; E14.0  [3] (🛝..🛟)    playground slide..ring buoy
        { Start: 0x1F6E0, End: 0x1F6E5, Type: AGS.Extended_Pictographic }, ; E0.7   [6] (🛠️..🛥️)    hammer and wrench..motor boat
        { Start: 0x1F6EB, End: 0x1F6EC, Type: AGS.Extended_Pictographic }, ; E1.0   [2] (🛫..🛬)    airplane departure..airplane arrival
        { Start: 0x1F6ED, End: 0x1F6EF, Type: AGS.Extended_Pictographic }, ; E0.0   [3] (🛭..🛯)    <reserved-1F6ED>..<reserved-1F6EF>
        { Start: 0x1F6F4, End: 0x1F6F6, Type: AGS.Extended_Pictographic }, ; E3.0   [3] (🛴..🛶)    kick scooter..canoe
        { Start: 0x1F6F7, End: 0x1F6F8, Type: AGS.Extended_Pictographic }, ; E5.0   [2] (🛷..🛸)    sled..flying saucer
        { Start: 0x1F6FB, End: 0x1F6FC, Type: AGS.Extended_Pictographic }, ; E13.0  [2] (🛻..🛼)    pickup truck..roller skate
        { Start: 0x1F6FD, End: 0x1F6FF, Type: AGS.Extended_Pictographic }, ; E0.0   [3] (🛽..🛿)    <reserved-1F6FD>..<reserved-1F6FF>
        { Start: 0x1F7DA, End: 0x1F7DF, Type: AGS.Extended_Pictographic }, ; E0.0   [6] (🟚..🟟)    <reserved-1F7DA>..<reserved-1F7DF>
        { Start: 0x1F7E0, End: 0x1F7EB, Type: AGS.Extended_Pictographic }, ; E12.0 [12] (🟠..🟫)    orange circle..brown square
        { Start: 0x1F7EC, End: 0x1F7EF, Type: AGS.Extended_Pictographic }, ; E0.0   [4] (🟬..🟯)    <reserved-1F7EC>..<reserved-1F7EF>
        { Start: 0x1F7F1, End: 0x1F7FF, Type: AGS.Extended_Pictographic }, ; E0.0  [15] (🟱..🟿)    <reserved-1F7F1>..<reserved-1F7FF>
        { Start: 0x1F80C, End: 0x1F80F, Type: AGS.Extended_Pictographic }, ; E0.0   [4] (🠌..🠏)    <reserved-1F80C>..<reserved-1F80F>
        { Start: 0x1F848, End: 0x1F84F, Type: AGS.Extended_Pictographic }, ; E0.0   [8] (🡈..🡏)    <reserved-1F848>..<reserved-1F84F>
        { Start: 0x1F85A, End: 0x1F85F, Type: AGS.Extended_Pictographic }, ; E0.0   [6] (🡚..🡟)    <reserved-1F85A>..<reserved-1F85F>
        { Start: 0x1F888, End: 0x1F88F, Type: AGS.Extended_Pictographic }, ; E0.0   [8] (🢈..🢏)    <reserved-1F888>..<reserved-1F88F>
        { Start: 0x1F8AE, End: 0x1F8AF, Type: AGS.Extended_Pictographic }, ; E0.0   [2] (🢮..🢯)    <reserved-1F8AE>..<reserved-1F8AF>
        { Start: 0x1F8BC, End: 0x1F8BF, Type: AGS.Extended_Pictographic }, ; E0.0   [4] (🢼..🢿)    <reserved-1F8BC>..<reserved-1F8BF>
        { Start: 0x1F8C2, End: 0x1F8CF, Type: AGS.Extended_Pictographic }, ; E0.0  [14] (🣂..🣏)    <reserved-1F8C2>..<reserved-1F8CF>
        { Start: 0x1F8D9, End: 0x1F8FF, Type: AGS.Extended_Pictographic }, ; E0.0  [39] (🣙..🣿)    <reserved-1F8D9>..<reserved-1F8FF>
        { Start: 0x1F90D, End: 0x1F90F, Type: AGS.Extended_Pictographic }, ; E12.0  [3] (🤍..🤏)    white heart..pinching hand
        { Start: 0x1F910, End: 0x1F918, Type: AGS.Extended_Pictographic }, ; E1.0   [9] (🤐..🤘)    zipper-mouth face..sign of the horns
        { Start: 0x1F919, End: 0x1F91E, Type: AGS.Extended_Pictographic }, ; E3.0   [6] (🤙..🤞)    call me hand..crossed fingers
        { Start: 0x1F920, End: 0x1F927, Type: AGS.Extended_Pictographic }, ; E3.0   [8] (🤠..🤧)    cowboy hat face..sneezing face
        { Start: 0x1F928, End: 0x1F92F, Type: AGS.Extended_Pictographic }, ; E5.0   [8] (🤨..🤯)    face with raised eyebrow..exploding head
        { Start: 0x1F931, End: 0x1F932, Type: AGS.Extended_Pictographic }, ; E5.0   [2] (🤱..🤲)    breast-feeding..palms up together
        { Start: 0x1F933, End: 0x1F93A, Type: AGS.Extended_Pictographic }, ; E3.0   [8] (🤳..🤺)    selfie..person fencing
        { Start: 0x1F93C, End: 0x1F93E, Type: AGS.Extended_Pictographic }, ; E3.0   [3] (🤼..🤾)    people wrestling..person playing handball
        { Start: 0x1F940, End: 0x1F945, Type: AGS.Extended_Pictographic }, ; E3.0   [6] (🥀..🥅)    wilted flower..goal net
        { Start: 0x1F947, End: 0x1F94B, Type: AGS.Extended_Pictographic }, ; E3.0   [5] (🥇..🥋)    1st place medal..martial arts uniform
        { Start: 0x1F94D, End: 0x1F94F, Type: AGS.Extended_Pictographic }, ; E11.0  [3] (🥍..🥏)    lacrosse..flying disc
        { Start: 0x1F950, End: 0x1F95E, Type: AGS.Extended_Pictographic }, ; E3.0  [15] (🥐..🥞)    croissant..pancakes
        { Start: 0x1F95F, End: 0x1F96B, Type: AGS.Extended_Pictographic }, ; E5.0  [13] (🥟..🥫)    dumpling..canned food
        { Start: 0x1F96C, End: 0x1F970, Type: AGS.Extended_Pictographic }, ; E11.0  [5] (🥬..🥰)    leafy green..smiling face with hearts
        { Start: 0x1F973, End: 0x1F976, Type: AGS.Extended_Pictographic }, ; E11.0  [4] (🥳..🥶)    partying face..cold face
        { Start: 0x1F977, End: 0x1F978, Type: AGS.Extended_Pictographic }, ; E13.0  [2] (🥷..🥸)    ninja..disguised face
        { Start: 0x1F97C, End: 0x1F97F, Type: AGS.Extended_Pictographic }, ; E11.0  [4] (🥼..🥿)    lab coat..flat shoe
        { Start: 0x1F980, End: 0x1F984, Type: AGS.Extended_Pictographic }, ; E1.0   [5] (🦀..🦄)    crab..unicorn
        { Start: 0x1F985, End: 0x1F991, Type: AGS.Extended_Pictographic }, ; E3.0  [13] (🦅..🦑)    eagle..squid
        { Start: 0x1F992, End: 0x1F997, Type: AGS.Extended_Pictographic }, ; E5.0   [6] (🦒..🦗)    giraffe..cricket
        { Start: 0x1F998, End: 0x1F9A2, Type: AGS.Extended_Pictographic }, ; E11.0 [11] (🦘..🦢)    kangaroo..swan
        { Start: 0x1F9A3, End: 0x1F9A4, Type: AGS.Extended_Pictographic }, ; E13.0  [2] (🦣..🦤)    mammoth..dodo
        { Start: 0x1F9A5, End: 0x1F9AA, Type: AGS.Extended_Pictographic }, ; E12.0  [6] (🦥..🦪)    sloth..oyster
        { Start: 0x1F9AB, End: 0x1F9AD, Type: AGS.Extended_Pictographic }, ; E13.0  [3] (🦫..🦭)    beaver..seal
        { Start: 0x1F9AE, End: 0x1F9AF, Type: AGS.Extended_Pictographic }, ; E12.0  [2] (🦮..🦯)    guide dog..white cane
        { Start: 0x1F9B0, End: 0x1F9B9, Type: AGS.Extended_Pictographic }, ; E11.0 [10] (🦰..🦹)    red hair..supervillain
        { Start: 0x1F9BA, End: 0x1F9BF, Type: AGS.Extended_Pictographic }, ; E12.0  [6] (🦺..🦿)    safety vest..mechanical leg
        { Start: 0x1F9C1, End: 0x1F9C2, Type: AGS.Extended_Pictographic }, ; E11.0  [2] (🧁..🧂)    cupcake..salt
        { Start: 0x1F9C3, End: 0x1F9CA, Type: AGS.Extended_Pictographic }, ; E12.0  [8] (🧃..🧊)    beverage box..ice
        { Start: 0x1F9CD, End: 0x1F9CF, Type: AGS.Extended_Pictographic }, ; E12.0  [3] (🧍..🧏)    person standing..deaf person
        { Start: 0x1F9D0, End: 0x1F9E6, Type: AGS.Extended_Pictographic }, ; E5.0  [23] (🧐..🧦)    face with monocle..socks
        { Start: 0x1F9E7, End: 0x1F9FF, Type: AGS.Extended_Pictographic }, ; E11.0 [25] (🧧..🧿)    red envelope..nazar amulet
        { Start: 0x1FA58, End: 0x1FA5F, Type: AGS.Extended_Pictographic }, ; E0.0   [8] (🩘..🩟)    <reserved-1FA58>..<reserved-1FA5F>
        { Start: 0x1FA6E, End: 0x1FA6F, Type: AGS.Extended_Pictographic }, ; E0.0   [2] (🩮..🩯)    <reserved-1FA6E>..<reserved-1FA6F>
        { Start: 0x1FA70, End: 0x1FA73, Type: AGS.Extended_Pictographic }, ; E12.0  [4] (🩰..🩳)    ballet shoes..shorts
        { Start: 0x1FA75, End: 0x1FA77, Type: AGS.Extended_Pictographic }, ; E15.0  [3] (🩵..🩷)    light blue heart..pink heart
        { Start: 0x1FA78, End: 0x1FA7A, Type: AGS.Extended_Pictographic }, ; E12.0  [3] (🩸..🩺)    drop of blood..stethoscope
        { Start: 0x1FA7B, End: 0x1FA7C, Type: AGS.Extended_Pictographic }, ; E14.0  [2] (🩻..🩼)    x-ray..crutch
        { Start: 0x1FA7D, End: 0x1FA7F, Type: AGS.Extended_Pictographic }, ; E0.0   [3] (🩽..🩿)    <reserved-1FA7D>..<reserved-1FA7F>
        { Start: 0x1FA80, End: 0x1FA82, Type: AGS.Extended_Pictographic }, ; E12.0  [3] (🪀..🪂)    yo-yo..parachute
        { Start: 0x1FA83, End: 0x1FA86, Type: AGS.Extended_Pictographic }, ; E13.0  [4] (🪃..🪆)    boomerang..nesting dolls
        { Start: 0x1FA87, End: 0x1FA88, Type: AGS.Extended_Pictographic }, ; E15.0  [2] (🪇..🪈)    maracas..flute
        { Start: 0x1FA8B, End: 0x1FA8D, Type: AGS.Extended_Pictographic }, ; E0.0   [3] (🪋..🪍)    <reserved-1FA8B>..<reserved-1FA8D>
        { Start: 0x1FA90, End: 0x1FA95, Type: AGS.Extended_Pictographic }, ; E12.0  [6] (🪐..🪕)    ringed planet..banjo
        { Start: 0x1FA96, End: 0x1FAA8, Type: AGS.Extended_Pictographic }, ; E13.0 [19] (🪖..🪨)    military helmet..rock
        { Start: 0x1FAA9, End: 0x1FAAC, Type: AGS.Extended_Pictographic }, ; E14.0  [4] (🪩..🪬)    mirror ball..hamsa
        { Start: 0x1FAAD, End: 0x1FAAF, Type: AGS.Extended_Pictographic }, ; E15.0  [3] (🪭..🪯)    folding hand fan..khanda
        { Start: 0x1FAB0, End: 0x1FAB6, Type: AGS.Extended_Pictographic }, ; E13.0  [7] (🪰..🪶)    fly..feather
        { Start: 0x1FAB7, End: 0x1FABA, Type: AGS.Extended_Pictographic }, ; E14.0  [4] (🪷..🪺)    lotus..nest with eggs
        { Start: 0x1FABB, End: 0x1FABD, Type: AGS.Extended_Pictographic }, ; E15.0  [3] (🪻..🪽)    hyacinth..wing
        { Start: 0x1FAC0, End: 0x1FAC2, Type: AGS.Extended_Pictographic }, ; E13.0  [3] (🫀..🫂)    anatomical heart..people hugging
        { Start: 0x1FAC3, End: 0x1FAC5, Type: AGS.Extended_Pictographic }, ; E14.0  [3] (🫃..🫅)    pregnant man..person with crown
        { Start: 0x1FAC9, End: 0x1FACC, Type: AGS.Extended_Pictographic }, ; E0.0   [4] (🫉..🫌)    <reserved-1FAC9>..<reserved-1FACC>
        { Start: 0x1FACE, End: 0x1FACF, Type: AGS.Extended_Pictographic }, ; E15.0  [2] (🫎..🫏)    moose..donkey
        { Start: 0x1FAD0, End: 0x1FAD6, Type: AGS.Extended_Pictographic }, ; E13.0  [7] (🫐..🫖)    blueberries..teapot
        { Start: 0x1FAD7, End: 0x1FAD9, Type: AGS.Extended_Pictographic }, ; E14.0  [3] (🫗..🫙)    pouring liquid..jar
        { Start: 0x1FADA, End: 0x1FADB, Type: AGS.Extended_Pictographic }, ; E15.0  [2] (🫚..🫛)    ginger root..pea pod
        { Start: 0x1FADD, End: 0x1FADE, Type: AGS.Extended_Pictographic }, ; E0.0   [2] (🫝..🫞)    <reserved-1FADD>..<reserved-1FADE>
        { Start: 0x1FAE0, End: 0x1FAE7, Type: AGS.Extended_Pictographic }, ; E14.0  [8] (🫠..🫧)    melting face..bubbles
        { Start: 0x1FAEB, End: 0x1FAEE, Type: AGS.Extended_Pictographic }, ; E0.0   [4] (🫫..🫮)    <reserved-1FAEB>..<reserved-1FAEE>
        { Start: 0x1FAF0, End: 0x1FAF6, Type: AGS.Extended_Pictographic }, ; E14.0  [7] (🫰..🫶)    hand with index finger and thumb crossed..heart hands
        { Start: 0x1FAF7, End: 0x1FAF8, Type: AGS.Extended_Pictographic }, ; E15.0  [2] (🫷..🫸)    leftwards pushing hand..rightwards pushing hand
        { Start: 0x1FAF9, End: 0x1FAFF, Type: AGS.Extended_Pictographic }, ; E0.0   [7] (🫹..🫿)    <reserved-1FAF9>..<reserved-1FAFF>
        { Start: 0x1FC00, End: 0x1FFFD, Type: AGS.Extended_Pictographic }, ; E0.0[1022] (🰀..🿽)    <reserved-1FC00>..<reserved-1FFFD>
    ]
    static LVTRanges1 := [
        { Start: 0xAC01,  End: 0xAC1B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GAG..HANGUL SYLLABLE GAH
        { Start: 0xAC1D,  End: 0xAC37,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GAEG..HANGUL SYLLABLE GAEH
        { Start: 0xAC39,  End: 0xAC53,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GYAG..HANGUL SYLLABLE GYAH
        { Start: 0xAC55,  End: 0xAC6F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GYAEG..HANGUL SYLLABLE GYAEH
        { Start: 0xAC71,  End: 0xAC8B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GEOG..HANGUL SYLLABLE GEOH
        { Start: 0xAC8D,  End: 0xACA7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GEG..HANGUL SYLLABLE GEH
        { Start: 0xACA9,  End: 0xACC3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GYEOG..HANGUL SYLLABLE GYEOH
        { Start: 0xACC5,  End: 0xACDF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GYEG..HANGUL SYLLABLE GYEH
        { Start: 0xACE1,  End: 0xACFB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GOG..HANGUL SYLLABLE GOH
        { Start: 0xACFD,  End: 0xAD17,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GWAG..HANGUL SYLLABLE GWAH
        { Start: 0xAD19,  End: 0xAD33,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GWAEG..HANGUL SYLLABLE GWAEH
        { Start: 0xAD35,  End: 0xAD4F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GOEG..HANGUL SYLLABLE GOEH
        { Start: 0xAD51,  End: 0xAD6B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GYOG..HANGUL SYLLABLE GYOH
        { Start: 0xAD6D,  End: 0xAD87,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GUG..HANGUL SYLLABLE GUH
        { Start: 0xAD89,  End: 0xADA3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GWEOG..HANGUL SYLLABLE GWEOH
        { Start: 0xADA5,  End: 0xADBF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GWEG..HANGUL SYLLABLE GWEH
        { Start: 0xADC1,  End: 0xADDB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GWIG..HANGUL SYLLABLE GWIH
        { Start: 0xADDD,  End: 0xADF7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GYUG..HANGUL SYLLABLE GYUH
        { Start: 0xADF9,  End: 0xAE13,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GEUG..HANGUL SYLLABLE GEUH
        { Start: 0xAE15,  End: 0xAE2F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GYIG..HANGUL SYLLABLE GYIH
        { Start: 0xAE31,  End: 0xAE4B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GIG..HANGUL SYLLABLE GIH
        { Start: 0xAE4D,  End: 0xAE67,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GGAG..HANGUL SYLLABLE GGAH
        { Start: 0xAE69,  End: 0xAE83,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GGAEG..HANGUL SYLLABLE GGAEH
        { Start: 0xAE85,  End: 0xAE9F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GGYAG..HANGUL SYLLABLE GGYAH
        { Start: 0xAEA1,  End: 0xAEBB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GGYAEG..HANGUL SYLLABLE GGYAEH
        { Start: 0xAEBD,  End: 0xAED7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GGEOG..HANGUL SYLLABLE GGEOH
        { Start: 0xAED9,  End: 0xAEF3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GGEG..HANGUL SYLLABLE GGEH
        { Start: 0xAEF5,  End: 0xAF0F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GGYEOG..HANGUL SYLLABLE GGYEOH
        { Start: 0xAF11,  End: 0xAF2B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GGYEG..HANGUL SYLLABLE GGYEH
        { Start: 0xAF2D,  End: 0xAF47,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GGOG..HANGUL SYLLABLE GGOH
        { Start: 0xAF49,  End: 0xAF63,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GGWAG..HANGUL SYLLABLE GGWAH
        { Start: 0xAF65,  End: 0xAF7F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GGWAEG..HANGUL SYLLABLE GGWAEH
        { Start: 0xAF81,  End: 0xAF9B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GGOEG..HANGUL SYLLABLE GGOEH
        { Start: 0xAF9D,  End: 0xAFB7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GGYOG..HANGUL SYLLABLE GGYOH
        { Start: 0xAFB9,  End: 0xAFD3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GGUG..HANGUL SYLLABLE GGUH
        { Start: 0xAFD5,  End: 0xAFEF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GGWEOG..HANGUL SYLLABLE GGWEOH
        { Start: 0xAFF1,  End: 0xB00B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GGWEG..HANGUL SYLLABLE GGWEH
        { Start: 0xB00D,  End: 0xB027,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GGWIG..HANGUL SYLLABLE GGWIH
        { Start: 0xB029,  End: 0xB043,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GGYUG..HANGUL SYLLABLE GGYUH
        { Start: 0xB045,  End: 0xB05F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GGEUG..HANGUL SYLLABLE GGEUH
        { Start: 0xB061,  End: 0xB07B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GGYIG..HANGUL SYLLABLE GGYIH
        { Start: 0xB07D,  End: 0xB097,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE GGIG..HANGUL SYLLABLE GGIH
        { Start: 0xB099,  End: 0xB0B3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE NAG..HANGUL SYLLABLE NAH
        { Start: 0xB0B5,  End: 0xB0CF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE NAEG..HANGUL SYLLABLE NAEH
        { Start: 0xB0D1,  End: 0xB0EB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE NYAG..HANGUL SYLLABLE NYAH
        { Start: 0xB0ED,  End: 0xB107,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE NYAEG..HANGUL SYLLABLE NYAEH
        { Start: 0xB109,  End: 0xB123,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE NEOG..HANGUL SYLLABLE NEOH
        { Start: 0xB125,  End: 0xB13F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE NEG..HANGUL SYLLABLE NEH
        { Start: 0xB141,  End: 0xB15B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE NYEOG..HANGUL SYLLABLE NYEOH
        { Start: 0xB15D,  End: 0xB177,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE NYEG..HANGUL SYLLABLE NYEH
        { Start: 0xB179,  End: 0xB193,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE NOG..HANGUL SYLLABLE NOH
        { Start: 0xB195,  End: 0xB1AF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE NWAG..HANGUL SYLLABLE NWAH
        { Start: 0xB1B1,  End: 0xB1CB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE NWAEG..HANGUL SYLLABLE NWAEH
        { Start: 0xB1CD,  End: 0xB1E7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE NOEG..HANGUL SYLLABLE NOEH
        { Start: 0xB1E9,  End: 0xB203,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE NYOG..HANGUL SYLLABLE NYOH
        { Start: 0xB205,  End: 0xB21F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE NUG..HANGUL SYLLABLE NUH
        { Start: 0xB221,  End: 0xB23B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE NWEOG..HANGUL SYLLABLE NWEOH
        { Start: 0xB23D,  End: 0xB257,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE NWEG..HANGUL SYLLABLE NWEH
        { Start: 0xB259,  End: 0xB273,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE NWIG..HANGUL SYLLABLE NWIH
        { Start: 0xB275,  End: 0xB28F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE NYUG..HANGUL SYLLABLE NYUH
        { Start: 0xB291,  End: 0xB2AB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE NEUG..HANGUL SYLLABLE NEUH
        { Start: 0xB2AD,  End: 0xB2C7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE NYIG..HANGUL SYLLABLE NYIH
        { Start: 0xB2C9,  End: 0xB2E3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE NIG..HANGUL SYLLABLE NIH
        { Start: 0xB2E5,  End: 0xB2FF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DAG..HANGUL SYLLABLE DAH
        { Start: 0xB301,  End: 0xB31B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DAEG..HANGUL SYLLABLE DAEH
        { Start: 0xB31D,  End: 0xB337,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DYAG..HANGUL SYLLABLE DYAH
        { Start: 0xB339,  End: 0xB353,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DYAEG..HANGUL SYLLABLE DYAEH
        { Start: 0xB355,  End: 0xB36F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DEOG..HANGUL SYLLABLE DEOH
        { Start: 0xB371,  End: 0xB38B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DEG..HANGUL SYLLABLE DEH
        { Start: 0xB38D,  End: 0xB3A7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DYEOG..HANGUL SYLLABLE DYEOH
        { Start: 0xB3A9,  End: 0xB3C3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DYEG..HANGUL SYLLABLE DYEH
        { Start: 0xB3C5,  End: 0xB3DF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DOG..HANGUL SYLLABLE DOH
        { Start: 0xB3E1,  End: 0xB3FB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DWAG..HANGUL SYLLABLE DWAH
        { Start: 0xB3FD,  End: 0xB417,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DWAEG..HANGUL SYLLABLE DWAEH
        { Start: 0xB419,  End: 0xB433,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DOEG..HANGUL SYLLABLE DOEH
        { Start: 0xB435,  End: 0xB44F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DYOG..HANGUL SYLLABLE DYOH
        { Start: 0xB451,  End: 0xB46B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DUG..HANGUL SYLLABLE DUH
        { Start: 0xB46D,  End: 0xB487,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DWEOG..HANGUL SYLLABLE DWEOH
        { Start: 0xB489,  End: 0xB4A3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DWEG..HANGUL SYLLABLE DWEH
        { Start: 0xB4A5,  End: 0xB4BF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DWIG..HANGUL SYLLABLE DWIH
        { Start: 0xB4C1,  End: 0xB4DB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DYUG..HANGUL SYLLABLE DYUH
        { Start: 0xB4DD,  End: 0xB4F7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DEUG..HANGUL SYLLABLE DEUH
        { Start: 0xB4F9,  End: 0xB513,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DYIG..HANGUL SYLLABLE DYIH
        { Start: 0xB515,  End: 0xB52F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DIG..HANGUL SYLLABLE DIH
        { Start: 0xB531,  End: 0xB54B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DDAG..HANGUL SYLLABLE DDAH
        { Start: 0xB54D,  End: 0xB567,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DDAEG..HANGUL SYLLABLE DDAEH
        { Start: 0xB569,  End: 0xB583,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DDYAG..HANGUL SYLLABLE DDYAH
        { Start: 0xB585,  End: 0xB59F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DDYAEG..HANGUL SYLLABLE DDYAEH
        { Start: 0xB5A1,  End: 0xB5BB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DDEOG..HANGUL SYLLABLE DDEOH
        { Start: 0xB5BD,  End: 0xB5D7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DDEG..HANGUL SYLLABLE DDEH
        { Start: 0xB5D9,  End: 0xB5F3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DDYEOG..HANGUL SYLLABLE DDYEOH
        { Start: 0xB5F5,  End: 0xB60F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DDYEG..HANGUL SYLLABLE DDYEH
        { Start: 0xB611,  End: 0xB62B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DDOG..HANGUL SYLLABLE DDOH
        { Start: 0xB62D,  End: 0xB647,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DDWAG..HANGUL SYLLABLE DDWAH
        { Start: 0xB649,  End: 0xB663,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DDWAEG..HANGUL SYLLABLE DDWAEH
        { Start: 0xB665,  End: 0xB67F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DDOEG..HANGUL SYLLABLE DDOEH
        { Start: 0xB681,  End: 0xB69B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DDYOG..HANGUL SYLLABLE DDYOH
        { Start: 0xB69D,  End: 0xB6B7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DDUG..HANGUL SYLLABLE DDUH
        { Start: 0xB6B9,  End: 0xB6D3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DDWEOG..HANGUL SYLLABLE DDWEOH
        { Start: 0xB6D5,  End: 0xB6EF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DDWEG..HANGUL SYLLABLE DDWEH
        { Start: 0xB6F1,  End: 0xB70B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DDWIG..HANGUL SYLLABLE DDWIH
        { Start: 0xB70D,  End: 0xB727,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DDYUG..HANGUL SYLLABLE DDYUH
        { Start: 0xB729,  End: 0xB743,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DDEUG..HANGUL SYLLABLE DDEUH
        { Start: 0xB745,  End: 0xB75F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DDYIG..HANGUL SYLLABLE DDYIH
        { Start: 0xB761,  End: 0xB77B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE DDIG..HANGUL SYLLABLE DDIH
        { Start: 0xB77D,  End: 0xB797,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE RAG..HANGUL SYLLABLE RAH
        { Start: 0xB799,  End: 0xB7B3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE RAEG..HANGUL SYLLABLE RAEH
        { Start: 0xB7B5,  End: 0xB7CF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE RYAG..HANGUL SYLLABLE RYAH
        { Start: 0xB7D1,  End: 0xB7EB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE RYAEG..HANGUL SYLLABLE RYAEH
        { Start: 0xB7ED,  End: 0xB807,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE REOG..HANGUL SYLLABLE REOH
        { Start: 0xB809,  End: 0xB823,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE REG..HANGUL SYLLABLE REH
        { Start: 0xB825,  End: 0xB83F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE RYEOG..HANGUL SYLLABLE RYEOH
        { Start: 0xB841,  End: 0xB85B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE RYEG..HANGUL SYLLABLE RYEH
        { Start: 0xB85D,  End: 0xB877,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE ROG..HANGUL SYLLABLE ROH
        { Start: 0xB879,  End: 0xB893,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE RWAG..HANGUL SYLLABLE RWAH
        { Start: 0xB895,  End: 0xB8AF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE RWAEG..HANGUL SYLLABLE RWAEH
        { Start: 0xB8B1,  End: 0xB8CB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE ROEG..HANGUL SYLLABLE ROEH
        { Start: 0xB8CD,  End: 0xB8E7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE RYOG..HANGUL SYLLABLE RYOH
        { Start: 0xB8E9,  End: 0xB903,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE RUG..HANGUL SYLLABLE RUH
        { Start: 0xB905,  End: 0xB91F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE RWEOG..HANGUL SYLLABLE RWEOH
        { Start: 0xB921,  End: 0xB93B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE RWEG..HANGUL SYLLABLE RWEH
        { Start: 0xB93D,  End: 0xB957,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE RWIG..HANGUL SYLLABLE RWIH
        { Start: 0xB959,  End: 0xB973,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE RYUG..HANGUL SYLLABLE RYUH
        { Start: 0xB975,  End: 0xB98F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE REUG..HANGUL SYLLABLE REUH
        { Start: 0xB991,  End: 0xB9AB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE RYIG..HANGUL SYLLABLE RYIH
        { Start: 0xB9AD,  End: 0xB9C7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE RIG..HANGUL SYLLABLE RIH
        { Start: 0xB9C9,  End: 0xB9E3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE MAG..HANGUL SYLLABLE MAH
        { Start: 0xB9E5,  End: 0xB9FF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE MAEG..HANGUL SYLLABLE MAEH
        { Start: 0xBA01,  End: 0xBA1B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE MYAG..HANGUL SYLLABLE MYAH
        { Start: 0xBA1D,  End: 0xBA37,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE MYAEG..HANGUL SYLLABLE MYAEH
        { Start: 0xBA39,  End: 0xBA53,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE MEOG..HANGUL SYLLABLE MEOH
        { Start: 0xBA55,  End: 0xBA6F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE MEG..HANGUL SYLLABLE MEH
        { Start: 0xBA71,  End: 0xBA8B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE MYEOG..HANGUL SYLLABLE MYEOH
        { Start: 0xBA8D,  End: 0xBAA7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE MYEG..HANGUL SYLLABLE MYEH
        { Start: 0xBAA9,  End: 0xBAC3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE MOG..HANGUL SYLLABLE MOH
        { Start: 0xBAC5,  End: 0xBADF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE MWAG..HANGUL SYLLABLE MWAH
        { Start: 0xBAE1,  End: 0xBAFB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE MWAEG..HANGUL SYLLABLE MWAEH
        { Start: 0xBAFD,  End: 0xBB17,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE MOEG..HANGUL SYLLABLE MOEH
        { Start: 0xBB19,  End: 0xBB33,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE MYOG..HANGUL SYLLABLE MYOH
        { Start: 0xBB35,  End: 0xBB4F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE MUG..HANGUL SYLLABLE MUH
        { Start: 0xBB51,  End: 0xBB6B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE MWEOG..HANGUL SYLLABLE MWEOH
        { Start: 0xBB6D,  End: 0xBB87,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE MWEG..HANGUL SYLLABLE MWEH
        { Start: 0xBB89,  End: 0xBBA3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE MWIG..HANGUL SYLLABLE MWIH
        { Start: 0xBBA5,  End: 0xBBBF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE MYUG..HANGUL SYLLABLE MYUH
        { Start: 0xBBC1,  End: 0xBBDB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE MEUG..HANGUL SYLLABLE MEUH
        { Start: 0xBBDD,  End: 0xBBF7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE MYIG..HANGUL SYLLABLE MYIH
        { Start: 0xBBF9,  End: 0xBC13,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE MIG..HANGUL SYLLABLE MIH
        { Start: 0xBC15,  End: 0xBC2F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BAG..HANGUL SYLLABLE BAH
        { Start: 0xBC31,  End: 0xBC4B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BAEG..HANGUL SYLLABLE BAEH
        { Start: 0xBC4D,  End: 0xBC67,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BYAG..HANGUL SYLLABLE BYAH
        { Start: 0xBC69,  End: 0xBC83,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BYAEG..HANGUL SYLLABLE BYAEH
        { Start: 0xBC85,  End: 0xBC9F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BEOG..HANGUL SYLLABLE BEOH
        { Start: 0xBCA1,  End: 0xBCBB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BEG..HANGUL SYLLABLE BEH
        { Start: 0xBCBD,  End: 0xBCD7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BYEOG..HANGUL SYLLABLE BYEOH
        { Start: 0xBCD9,  End: 0xBCF3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BYEG..HANGUL SYLLABLE BYEH
        { Start: 0xBCF5,  End: 0xBD0F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BOG..HANGUL SYLLABLE BOH
        { Start: 0xBD11,  End: 0xBD2B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BWAG..HANGUL SYLLABLE BWAH
        { Start: 0xBD2D,  End: 0xBD47,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BWAEG..HANGUL SYLLABLE BWAEH
        { Start: 0xBD49,  End: 0xBD63,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BOEG..HANGUL SYLLABLE BOEH
        { Start: 0xBD65,  End: 0xBD7F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BYOG..HANGUL SYLLABLE BYOH
        { Start: 0xBD81,  End: 0xBD9B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BUG..HANGUL SYLLABLE BUH
        { Start: 0xBD9D,  End: 0xBDB7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BWEOG..HANGUL SYLLABLE BWEOH
        { Start: 0xBDB9,  End: 0xBDD3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BWEG..HANGUL SYLLABLE BWEH
        { Start: 0xBDD5,  End: 0xBDEF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BWIG..HANGUL SYLLABLE BWIH
        { Start: 0xBDF1,  End: 0xBE0B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BYUG..HANGUL SYLLABLE BYUH
        { Start: 0xBE0D,  End: 0xBE27,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BEUG..HANGUL SYLLABLE BEUH
        { Start: 0xBE29,  End: 0xBE43,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BYIG..HANGUL SYLLABLE BYIH
        { Start: 0xBE45,  End: 0xBE5F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BIG..HANGUL SYLLABLE BIH
        { Start: 0xBE61,  End: 0xBE7B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BBAG..HANGUL SYLLABLE BBAH
        { Start: 0xBE7D,  End: 0xBE97,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BBAEG..HANGUL SYLLABLE BBAEH
        { Start: 0xBE99,  End: 0xBEB3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BBYAG..HANGUL SYLLABLE BBYAH
        { Start: 0xBEB5,  End: 0xBECF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BBYAEG..HANGUL SYLLABLE BBYAEH
        { Start: 0xBED1,  End: 0xBEEB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BBEOG..HANGUL SYLLABLE BBEOH
        { Start: 0xBEED,  End: 0xBF07,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BBEG..HANGUL SYLLABLE BBEH
        { Start: 0xBF09,  End: 0xBF23,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BBYEOG..HANGUL SYLLABLE BBYEOH
        { Start: 0xBF25,  End: 0xBF3F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BBYEG..HANGUL SYLLABLE BBYEH
        { Start: 0xBF41,  End: 0xBF5B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BBOG..HANGUL SYLLABLE BBOH
        { Start: 0xBF5D,  End: 0xBF77,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BBWAG..HANGUL SYLLABLE BBWAH
        { Start: 0xBF79,  End: 0xBF93,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BBWAEG..HANGUL SYLLABLE BBWAEH
        { Start: 0xBF95,  End: 0xBFAF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BBOEG..HANGUL SYLLABLE BBOEH
        { Start: 0xBFB1,  End: 0xBFCB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BBYOG..HANGUL SYLLABLE BBYOH
        { Start: 0xBFCD,  End: 0xBFE7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BBUG..HANGUL SYLLABLE BBUH
        { Start: 0xBFE9,  End: 0xC003,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BBWEOG..HANGUL SYLLABLE BBWEOH
        { Start: 0xC005,  End: 0xC01F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BBWEG..HANGUL SYLLABLE BBWEH
        { Start: 0xC021,  End: 0xC03B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BBWIG..HANGUL SYLLABLE BBWIH
        { Start: 0xC03D,  End: 0xC057,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BBYUG..HANGUL SYLLABLE BBYUH
        { Start: 0xC059,  End: 0xC073,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BBEUG..HANGUL SYLLABLE BBEUH
        { Start: 0xC075,  End: 0xC08F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BBYIG..HANGUL SYLLABLE BBYIH
        { Start: 0xC091,  End: 0xC0AB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE BBIG..HANGUL SYLLABLE BBIH
        { Start: 0xC0AD,  End: 0xC0C7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SAG..HANGUL SYLLABLE SAH
        { Start: 0xC0C9,  End: 0xC0E3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SAEG..HANGUL SYLLABLE SAEH
        { Start: 0xC0E5,  End: 0xC0FF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SYAG..HANGUL SYLLABLE SYAH
        { Start: 0xC101,  End: 0xC11B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SYAEG..HANGUL SYLLABLE SYAEH
        { Start: 0xC11D,  End: 0xC137,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SEOG..HANGUL SYLLABLE SEOH
        { Start: 0xC139,  End: 0xC153,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SEG..HANGUL SYLLABLE SEH
        { Start: 0xC155,  End: 0xC16F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SYEOG..HANGUL SYLLABLE SYEOH
        { Start: 0xC171,  End: 0xC18B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SYEG..HANGUL SYLLABLE SYEH
        { Start: 0xC18D,  End: 0xC1A7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SOG..HANGUL SYLLABLE SOH
        { Start: 0xC1A9,  End: 0xC1C3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SWAG..HANGUL SYLLABLE SWAH
    ]
    static LVTRanges2 := [
        { Start: 0xC1C5,  End: 0xC1DF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SWAEG..HANGUL SYLLABLE SWAEH
        { Start: 0xC1E1,  End: 0xC1FB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SOEG..HANGUL SYLLABLE SOEH
        { Start: 0xC1FD,  End: 0xC217,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SYOG..HANGUL SYLLABLE SYOH
        { Start: 0xC219,  End: 0xC233,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SUG..HANGUL SYLLABLE SUH
        { Start: 0xC235,  End: 0xC24F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SWEOG..HANGUL SYLLABLE SWEOH
        { Start: 0xC251,  End: 0xC26B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SWEG..HANGUL SYLLABLE SWEH
        { Start: 0xC26D,  End: 0xC287,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SWIG..HANGUL SYLLABLE SWIH
        { Start: 0xC289,  End: 0xC2A3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SYUG..HANGUL SYLLABLE SYUH
        { Start: 0xC2A5,  End: 0xC2BF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SEUG..HANGUL SYLLABLE SEUH
        { Start: 0xC2C1,  End: 0xC2DB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SYIG..HANGUL SYLLABLE SYIH
        { Start: 0xC2DD,  End: 0xC2F7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SIG..HANGUL SYLLABLE SIH
        { Start: 0xC2F9,  End: 0xC313,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SSAG..HANGUL SYLLABLE SSAH
        { Start: 0xC315,  End: 0xC32F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SSAEG..HANGUL SYLLABLE SSAEH
        { Start: 0xC331,  End: 0xC34B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SSYAG..HANGUL SYLLABLE SSYAH
        { Start: 0xC34D,  End: 0xC367,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SSYAEG..HANGUL SYLLABLE SSYAEH
        { Start: 0xC369,  End: 0xC383,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SSEOG..HANGUL SYLLABLE SSEOH
        { Start: 0xC385,  End: 0xC39F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SSEG..HANGUL SYLLABLE SSEH
        { Start: 0xC3A1,  End: 0xC3BB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SSYEOG..HANGUL SYLLABLE SSYEOH
        { Start: 0xC3BD,  End: 0xC3D7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SSYEG..HANGUL SYLLABLE SSYEH
        { Start: 0xC3D9,  End: 0xC3F3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SSOG..HANGUL SYLLABLE SSOH
        { Start: 0xC3F5,  End: 0xC40F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SSWAG..HANGUL SYLLABLE SSWAH
        { Start: 0xC411,  End: 0xC42B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SSWAEG..HANGUL SYLLABLE SSWAEH
        { Start: 0xC42D,  End: 0xC447,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SSOEG..HANGUL SYLLABLE SSOEH
        { Start: 0xC449,  End: 0xC463,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SSYOG..HANGUL SYLLABLE SSYOH
        { Start: 0xC465,  End: 0xC47F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SSUG..HANGUL SYLLABLE SSUH
        { Start: 0xC481,  End: 0xC49B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SSWEOG..HANGUL SYLLABLE SSWEOH
        { Start: 0xC49D,  End: 0xC4B7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SSWEG..HANGUL SYLLABLE SSWEH
        { Start: 0xC4B9,  End: 0xC4D3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SSWIG..HANGUL SYLLABLE SSWIH
        { Start: 0xC4D5,  End: 0xC4EF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SSYUG..HANGUL SYLLABLE SSYUH
        { Start: 0xC4F1,  End: 0xC50B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SSEUG..HANGUL SYLLABLE SSEUH
        { Start: 0xC50D,  End: 0xC527,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SSYIG..HANGUL SYLLABLE SSYIH
        { Start: 0xC529,  End: 0xC543,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE SSIG..HANGUL SYLLABLE SSIH
        { Start: 0xC545,  End: 0xC55F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE AG..HANGUL SYLLABLE AH
        { Start: 0xC561,  End: 0xC57B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE AEG..HANGUL SYLLABLE AEH
        { Start: 0xC57D,  End: 0xC597,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE YAG..HANGUL SYLLABLE YAH
        { Start: 0xC599,  End: 0xC5B3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE YAEG..HANGUL SYLLABLE YAEH
        { Start: 0xC5B5,  End: 0xC5CF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE EOG..HANGUL SYLLABLE EOH
        { Start: 0xC5D1,  End: 0xC5EB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE EG..HANGUL SYLLABLE EH
        { Start: 0xC5ED,  End: 0xC607,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE YEOG..HANGUL SYLLABLE YEOH
        { Start: 0xC609,  End: 0xC623,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE YEG..HANGUL SYLLABLE YEH
        { Start: 0xC625,  End: 0xC63F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE OG..HANGUL SYLLABLE OH
        { Start: 0xC641,  End: 0xC65B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE WAG..HANGUL SYLLABLE WAH
        { Start: 0xC65D,  End: 0xC677,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE WAEG..HANGUL SYLLABLE WAEH
        { Start: 0xC679,  End: 0xC693,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE OEG..HANGUL SYLLABLE OEH
        { Start: 0xC695,  End: 0xC6AF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE YOG..HANGUL SYLLABLE YOH
        { Start: 0xC6B1,  End: 0xC6CB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE UG..HANGUL SYLLABLE UH
        { Start: 0xC6CD,  End: 0xC6E7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE WEOG..HANGUL SYLLABLE WEOH
        { Start: 0xC6E9,  End: 0xC703,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE WEG..HANGUL SYLLABLE WEH
        { Start: 0xC705,  End: 0xC71F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE WIG..HANGUL SYLLABLE WIH
        { Start: 0xC721,  End: 0xC73B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE YUG..HANGUL SYLLABLE YUH
        { Start: 0xC73D,  End: 0xC757,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE EUG..HANGUL SYLLABLE EUH
        { Start: 0xC759,  End: 0xC773,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE YIG..HANGUL SYLLABLE YIH
        { Start: 0xC775,  End: 0xC78F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE IG..HANGUL SYLLABLE IH
        { Start: 0xC791,  End: 0xC7AB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JAG..HANGUL SYLLABLE JAH
        { Start: 0xC7AD,  End: 0xC7C7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JAEG..HANGUL SYLLABLE JAEH
        { Start: 0xC7C9,  End: 0xC7E3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JYAG..HANGUL SYLLABLE JYAH
        { Start: 0xC7E5,  End: 0xC7FF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JYAEG..HANGUL SYLLABLE JYAEH
        { Start: 0xC801,  End: 0xC81B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JEOG..HANGUL SYLLABLE JEOH
        { Start: 0xC81D,  End: 0xC837,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JEG..HANGUL SYLLABLE JEH
        { Start: 0xC839,  End: 0xC853,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JYEOG..HANGUL SYLLABLE JYEOH
        { Start: 0xC855,  End: 0xC86F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JYEG..HANGUL SYLLABLE JYEH
        { Start: 0xC871,  End: 0xC88B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JOG..HANGUL SYLLABLE JOH
        { Start: 0xC88D,  End: 0xC8A7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JWAG..HANGUL SYLLABLE JWAH
        { Start: 0xC8A9,  End: 0xC8C3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JWAEG..HANGUL SYLLABLE JWAEH
        { Start: 0xC8C5,  End: 0xC8DF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JOEG..HANGUL SYLLABLE JOEH
        { Start: 0xC8E1,  End: 0xC8FB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JYOG..HANGUL SYLLABLE JYOH
        { Start: 0xC8FD,  End: 0xC917,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JUG..HANGUL SYLLABLE JUH
        { Start: 0xC919,  End: 0xC933,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JWEOG..HANGUL SYLLABLE JWEOH
        { Start: 0xC935,  End: 0xC94F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JWEG..HANGUL SYLLABLE JWEH
        { Start: 0xC951,  End: 0xC96B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JWIG..HANGUL SYLLABLE JWIH
        { Start: 0xC96D,  End: 0xC987,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JYUG..HANGUL SYLLABLE JYUH
        { Start: 0xC989,  End: 0xC9A3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JEUG..HANGUL SYLLABLE JEUH
        { Start: 0xC9A5,  End: 0xC9BF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JYIG..HANGUL SYLLABLE JYIH
        { Start: 0xC9C1,  End: 0xC9DB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JIG..HANGUL SYLLABLE JIH
        { Start: 0xC9DD,  End: 0xC9F7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JJAG..HANGUL SYLLABLE JJAH
        { Start: 0xC9F9,  End: 0xCA13,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JJAEG..HANGUL SYLLABLE JJAEH
        { Start: 0xCA15,  End: 0xCA2F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JJYAG..HANGUL SYLLABLE JJYAH
        { Start: 0xCA31,  End: 0xCA4B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JJYAEG..HANGUL SYLLABLE JJYAEH
        { Start: 0xCA4D,  End: 0xCA67,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JJEOG..HANGUL SYLLABLE JJEOH
        { Start: 0xCA69,  End: 0xCA83,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JJEG..HANGUL SYLLABLE JJEH
        { Start: 0xCA85,  End: 0xCA9F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JJYEOG..HANGUL SYLLABLE JJYEOH
        { Start: 0xCAA1,  End: 0xCABB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JJYEG..HANGUL SYLLABLE JJYEH
        { Start: 0xCABD,  End: 0xCAD7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JJOG..HANGUL SYLLABLE JJOH
        { Start: 0xCAD9,  End: 0xCAF3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JJWAG..HANGUL SYLLABLE JJWAH
        { Start: 0xCAF5,  End: 0xCB0F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JJWAEG..HANGUL SYLLABLE JJWAEH
        { Start: 0xCB11,  End: 0xCB2B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JJOEG..HANGUL SYLLABLE JJOEH
        { Start: 0xCB2D,  End: 0xCB47,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JJYOG..HANGUL SYLLABLE JJYOH
        { Start: 0xCB49,  End: 0xCB63,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JJUG..HANGUL SYLLABLE JJUH
        { Start: 0xCB65,  End: 0xCB7F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JJWEOG..HANGUL SYLLABLE JJWEOH
        { Start: 0xCB81,  End: 0xCB9B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JJWEG..HANGUL SYLLABLE JJWEH
        { Start: 0xCB9D,  End: 0xCBB7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JJWIG..HANGUL SYLLABLE JJWIH
        { Start: 0xCBB9,  End: 0xCBD3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JJYUG..HANGUL SYLLABLE JJYUH
        { Start: 0xCBD5,  End: 0xCBEF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JJEUG..HANGUL SYLLABLE JJEUH
        { Start: 0xCBF1,  End: 0xCC0B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JJYIG..HANGUL SYLLABLE JJYIH
        { Start: 0xCC0D,  End: 0xCC27,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE JJIG..HANGUL SYLLABLE JJIH
        { Start: 0xCC29,  End: 0xCC43,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE CAG..HANGUL SYLLABLE CAH
        { Start: 0xCC45,  End: 0xCC5F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE CAEG..HANGUL SYLLABLE CAEH
        { Start: 0xCC61,  End: 0xCC7B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE CYAG..HANGUL SYLLABLE CYAH
        { Start: 0xCC7D,  End: 0xCC97,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE CYAEG..HANGUL SYLLABLE CYAEH
        { Start: 0xCC99,  End: 0xCCB3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE CEOG..HANGUL SYLLABLE CEOH
        { Start: 0xCCB5,  End: 0xCCCF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE CEG..HANGUL SYLLABLE CEH
        { Start: 0xCCD1,  End: 0xCCEB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE CYEOG..HANGUL SYLLABLE CYEOH
        { Start: 0xCCED,  End: 0xCD07,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE CYEG..HANGUL SYLLABLE CYEH
        { Start: 0xCD09,  End: 0xCD23,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE COG..HANGUL SYLLABLE COH
        { Start: 0xCD25,  End: 0xCD3F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE CWAG..HANGUL SYLLABLE CWAH
        { Start: 0xCD41,  End: 0xCD5B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE CWAEG..HANGUL SYLLABLE CWAEH
        { Start: 0xCD5D,  End: 0xCD77,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE COEG..HANGUL SYLLABLE COEH
        { Start: 0xCD79,  End: 0xCD93,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE CYOG..HANGUL SYLLABLE CYOH
        { Start: 0xCD95,  End: 0xCDAF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE CUG..HANGUL SYLLABLE CUH
        { Start: 0xCDB1,  End: 0xCDCB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE CWEOG..HANGUL SYLLABLE CWEOH
        { Start: 0xCDCD,  End: 0xCDE7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE CWEG..HANGUL SYLLABLE CWEH
        { Start: 0xCDE9,  End: 0xCE03,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE CWIG..HANGUL SYLLABLE CWIH
        { Start: 0xCE05,  End: 0xCE1F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE CYUG..HANGUL SYLLABLE CYUH
        { Start: 0xCE21,  End: 0xCE3B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE CEUG..HANGUL SYLLABLE CEUH
        { Start: 0xCE3D,  End: 0xCE57,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE CYIG..HANGUL SYLLABLE CYIH
        { Start: 0xCE59,  End: 0xCE73,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE CIG..HANGUL SYLLABLE CIH
        { Start: 0xCE75,  End: 0xCE8F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE KAG..HANGUL SYLLABLE KAH
        { Start: 0xCE91,  End: 0xCEAB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE KAEG..HANGUL SYLLABLE KAEH
        { Start: 0xCEAD,  End: 0xCEC7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE KYAG..HANGUL SYLLABLE KYAH
        { Start: 0xCEC9,  End: 0xCEE3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE KYAEG..HANGUL SYLLABLE KYAEH
        { Start: 0xCEE5,  End: 0xCEFF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE KEOG..HANGUL SYLLABLE KEOH
        { Start: 0xCF01,  End: 0xCF1B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE KEG..HANGUL SYLLABLE KEH
        { Start: 0xCF1D,  End: 0xCF37,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE KYEOG..HANGUL SYLLABLE KYEOH
        { Start: 0xCF39,  End: 0xCF53,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE KYEG..HANGUL SYLLABLE KYEH
        { Start: 0xCF55,  End: 0xCF6F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE KOG..HANGUL SYLLABLE KOH
        { Start: 0xCF71,  End: 0xCF8B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE KWAG..HANGUL SYLLABLE KWAH
        { Start: 0xCF8D,  End: 0xCFA7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE KWAEG..HANGUL SYLLABLE KWAEH
        { Start: 0xCFA9,  End: 0xCFC3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE KOEG..HANGUL SYLLABLE KOEH
        { Start: 0xCFC5,  End: 0xCFDF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE KYOG..HANGUL SYLLABLE KYOH
        { Start: 0xCFE1,  End: 0xCFFB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE KUG..HANGUL SYLLABLE KUH
        { Start: 0xCFFD,  End: 0xD017,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE KWEOG..HANGUL SYLLABLE KWEOH
        { Start: 0xD019,  End: 0xD033,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE KWEG..HANGUL SYLLABLE KWEH
        { Start: 0xD035,  End: 0xD04F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE KWIG..HANGUL SYLLABLE KWIH
        { Start: 0xD051,  End: 0xD06B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE KYUG..HANGUL SYLLABLE KYUH
        { Start: 0xD06D,  End: 0xD087,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE KEUG..HANGUL SYLLABLE KEUH
        { Start: 0xD089,  End: 0xD0A3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE KYIG..HANGUL SYLLABLE KYIH
        { Start: 0xD0A5,  End: 0xD0BF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE KIG..HANGUL SYLLABLE KIH
        { Start: 0xD0C1,  End: 0xD0DB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE TAG..HANGUL SYLLABLE TAH
        { Start: 0xD0DD,  End: 0xD0F7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE TAEG..HANGUL SYLLABLE TAEH
        { Start: 0xD0F9,  End: 0xD113,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE TYAG..HANGUL SYLLABLE TYAH
        { Start: 0xD115,  End: 0xD12F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE TYAEG..HANGUL SYLLABLE TYAEH
        { Start: 0xD131,  End: 0xD14B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE TEOG..HANGUL SYLLABLE TEOH
        { Start: 0xD14D,  End: 0xD167,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE TEG..HANGUL SYLLABLE TEH
        { Start: 0xD169,  End: 0xD183,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE TYEOG..HANGUL SYLLABLE TYEOH
        { Start: 0xD185,  End: 0xD19F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE TYEG..HANGUL SYLLABLE TYEH
        { Start: 0xD1A1,  End: 0xD1BB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE TOG..HANGUL SYLLABLE TOH
        { Start: 0xD1BD,  End: 0xD1D7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE TWAG..HANGUL SYLLABLE TWAH
        { Start: 0xD1D9,  End: 0xD1F3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE TWAEG..HANGUL SYLLABLE TWAEH
        { Start: 0xD1F5,  End: 0xD20F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE TOEG..HANGUL SYLLABLE TOEH
        { Start: 0xD211,  End: 0xD22B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE TYOG..HANGUL SYLLABLE TYOH
        { Start: 0xD22D,  End: 0xD247,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE TUG..HANGUL SYLLABLE TUH
        { Start: 0xD249,  End: 0xD263,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE TWEOG..HANGUL SYLLABLE TWEOH
        { Start: 0xD265,  End: 0xD27F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE TWEG..HANGUL SYLLABLE TWEH
        { Start: 0xD281,  End: 0xD29B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE TWIG..HANGUL SYLLABLE TWIH
        { Start: 0xD29D,  End: 0xD2B7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE TYUG..HANGUL SYLLABLE TYUH
        { Start: 0xD2B9,  End: 0xD2D3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE TEUG..HANGUL SYLLABLE TEUH
        { Start: 0xD2D5,  End: 0xD2EF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE TYIG..HANGUL SYLLABLE TYIH
        { Start: 0xD2F1,  End: 0xD30B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE TIG..HANGUL SYLLABLE TIH
        { Start: 0xD30D,  End: 0xD327,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE PAG..HANGUL SYLLABLE PAH
        { Start: 0xD329,  End: 0xD343,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE PAEG..HANGUL SYLLABLE PAEH
        { Start: 0xD345,  End: 0xD35F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE PYAG..HANGUL SYLLABLE PYAH
        { Start: 0xD361,  End: 0xD37B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE PYAEG..HANGUL SYLLABLE PYAEH
        { Start: 0xD37D,  End: 0xD397,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE PEOG..HANGUL SYLLABLE PEOH
        { Start: 0xD399,  End: 0xD3B3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE PEG..HANGUL SYLLABLE PEH
        { Start: 0xD3B5,  End: 0xD3CF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE PYEOG..HANGUL SYLLABLE PYEOH
        { Start: 0xD3D1,  End: 0xD3EB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE PYEG..HANGUL SYLLABLE PYEH
        { Start: 0xD3ED,  End: 0xD407,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE POG..HANGUL SYLLABLE POH
        { Start: 0xD409,  End: 0xD423,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE PWAG..HANGUL SYLLABLE PWAH
        { Start: 0xD425,  End: 0xD43F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE PWAEG..HANGUL SYLLABLE PWAEH
        { Start: 0xD441,  End: 0xD45B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE POEG..HANGUL SYLLABLE POEH
        { Start: 0xD45D,  End: 0xD477,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE PYOG..HANGUL SYLLABLE PYOH
        { Start: 0xD479,  End: 0xD493,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE PUG..HANGUL SYLLABLE PUH
        { Start: 0xD495,  End: 0xD4AF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE PWEOG..HANGUL SYLLABLE PWEOH
        { Start: 0xD4B1,  End: 0xD4CB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE PWEG..HANGUL SYLLABLE PWEH
        { Start: 0xD4CD,  End: 0xD4E7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE PWIG..HANGUL SYLLABLE PWIH
        { Start: 0xD4E9,  End: 0xD503,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE PYUG..HANGUL SYLLABLE PYUH
        { Start: 0xD505,  End: 0xD51F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE PEUG..HANGUL SYLLABLE PEUH
        { Start: 0xD521,  End: 0xD53B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE PYIG..HANGUL SYLLABLE PYIH
        { Start: 0xD53D,  End: 0xD557,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE PIG..HANGUL SYLLABLE PIH
        { Start: 0xD559,  End: 0xD573,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE HAG..HANGUL SYLLABLE HAH
        { Start: 0xD575,  End: 0xD58F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE HAEG..HANGUL SYLLABLE HAEH
        { Start: 0xD591,  End: 0xD5AB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE HYAG..HANGUL SYLLABLE HYAH
        { Start: 0xD5AD,  End: 0xD5C7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE HYAEG..HANGUL SYLLABLE HYAEH
        { Start: 0xD5C9,  End: 0xD5E3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE HEOG..HANGUL SYLLABLE HEOH
        { Start: 0xD5E5,  End: 0xD5FF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE HEG..HANGUL SYLLABLE HEH
        { Start: 0xD601,  End: 0xD61B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE HYEOG..HANGUL SYLLABLE HYEOH
        { Start: 0xD61D,  End: 0xD637,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE HYEG..HANGUL SYLLABLE HYEH
        { Start: 0xD639,  End: 0xD653,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE HOG..HANGUL SYLLABLE HOH
        { Start: 0xD655,  End: 0xD66F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE HWAG..HANGUL SYLLABLE HWAH
        { Start: 0xD671,  End: 0xD68B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE HWAEG..HANGUL SYLLABLE HWAEH
        { Start: 0xD68D,  End: 0xD6A7,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE HOEG..HANGUL SYLLABLE HOEH
        { Start: 0xD6A9,  End: 0xD6C3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE HYOG..HANGUL SYLLABLE HYOH
        { Start: 0xD6C5,  End: 0xD6DF,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE HUG..HANGUL SYLLABLE HUH
        { Start: 0xD6E1,  End: 0xD6FB,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE HWEOG..HANGUL SYLLABLE HWEOH
        { Start: 0xD6FD,  End: 0xD717,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE HWEG..HANGUL SYLLABLE HWEH
        { Start: 0xD719,  End: 0xD733,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE HWIG..HANGUL SYLLABLE HWIH
        { Start: 0xD735,  End: 0xD74F,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE HYUG..HANGUL SYLLABLE HYUH
        { Start: 0xD751,  End: 0xD76B,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE HEUG..HANGUL SYLLABLE HEUH
        { Start: 0xD76D,  End: 0xD787,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE HYIG..HANGUL SYLLABLE HYIH
        { Start: 0xD789,  End: 0xD7A3,  Type: AGS.LVT },                   ;  Lo  [27] HANGUL SYLLABLE HIG..HANGUL SYLLABLE HIH
    ]
    static Regional_IndicatorRanges := [
        { Start: 0x1F1E6, End: 0x1F1FF, Type: AGS.Regional_Indicator },    ;  So  [26] REGIONAL INDICATOR SYMBOL LETTER A..REGIONAL INDICATOR SYMBOL LETTER Z
    ]

    static CodeSinglets1 := Map(
        0x06DD,  AGS.Prepend,               ; Cf       ARABIC END OF AYAH
        0x070F,  AGS.Prepend,               ; Cf       SYRIAC ABBREVIATION MARK
        0x08E2,  AGS.Prepend,               ; Cf       ARABIC DISPUTED END OF AYAH
        0x0D4E,  AGS.Prepend,               ; Lo       MALAYALAM LETTER DOT REPH
        0x110BD, AGS.Prepend,               ; Cf       KAITHI NUMBER SIGN
        0x110CD, AGS.Prepend,               ; Cf       KAITHI NUMBER SIGN ABOVE
        0x113D1, AGS.Prepend,               ; Lo       TULU-TIGALARI REPHA
        0x1193F, AGS.Prepend,               ; Lo       DIVES AKURU PREFIXED NASAL SIGN
        0x11941, AGS.Prepend,               ; Lo       DIVES AKURU INITIAL RA
        0x11D46, AGS.Prepend,               ; Lo       MASARAM GONDI REPHA
        0x11F02, AGS.Prepend,               ; Lo       KAWI SIGN REPHA
        0x000D,  AGS.CR,                    ; Cc       <control-000D>
        0x000A,  AGS.LF,                    ; Cc       <control-000A>
        0x00AD,  AGS.Control,               ; Cf       SOFT HYPHEN
        0x061C,  AGS.Control,               ; Cf       ARABIC LETTER MARK
        0x180E,  AGS.Control,               ; Cf       MONGOLIAN VOWEL SEPARATOR
        0x200B,  AGS.Control,               ; Cf       ZERO WIDTH SPACE
        0x2028,  AGS.Control,               ; Zl       LINE SEPARATOR
        0x2029,  AGS.Control,               ; Zp       PARAGRAPH SEPARATOR
        0x2065,  AGS.Control,               ; Cn       <reserved-2065>
        0xFEFF,  AGS.Control,               ; Cf       ZERO WIDTH NO-BREAK SPACE
        0xE0000, AGS.Control,               ; Cn       <reserved-E0000>
        0xE0001, AGS.Control,               ; Cf       LANGUAGE TAG
        0x05BF,  AGS.Extend,                ; Mn       HEBREW POINT RAFE
        0x05C7,  AGS.Extend,                ; Mn       HEBREW POINT QAMATS QATAN
        0x0670,  AGS.Extend,                ; Mn       ARABIC LETTER SUPERSCRIPT ALEF
        0x0711,  AGS.Extend,                ; Mn       SYRIAC LETTER SUPERSCRIPT ALAPH
        0x07FD,  AGS.Extend,                ; Mn       NKO DANTAYALAN
        0x093A,  AGS.Extend,                ; Mn       DEVANAGARI VOWEL SIGN OE
        0x093C,  AGS.Extend,                ; Mn       DEVANAGARI SIGN NUKTA
        0x094D,  AGS.Extend,                ; Mn       DEVANAGARI SIGN VIRAMA
        0x0981,  AGS.Extend,                ; Mn       BENGALI SIGN CANDRABINDU
        0x09BC,  AGS.Extend,                ; Mn       BENGALI SIGN NUKTA
        0x09BE,  AGS.Extend,                ; Mc       BENGALI VOWEL SIGN AA
        0x09CD,  AGS.Extend,                ; Mn       BENGALI SIGN VIRAMA
        0x09D7,  AGS.Extend,                ; Mc       BENGALI AU LENGTH MARK
        0x09FE,  AGS.Extend,                ; Mn       BENGALI SANDHI MARK
        0x0A3C,  AGS.Extend,                ; Mn       GURMUKHI SIGN NUKTA
        0x0A51,  AGS.Extend,                ; Mn       GURMUKHI SIGN UDAAT
        0x0A75,  AGS.Extend,                ; Mn       GURMUKHI SIGN YAKASH
        0x0ABC,  AGS.Extend,                ; Mn       GUJARATI SIGN NUKTA
        0x0ACD,  AGS.Extend,                ; Mn       GUJARATI SIGN VIRAMA
        0x0B01,  AGS.Extend,                ; Mn       ORIYA SIGN CANDRABINDU
        0x0B3C,  AGS.Extend,                ; Mn       ORIYA SIGN NUKTA
        0x0B3E,  AGS.Extend,                ; Mc       ORIYA VOWEL SIGN AA
        0x0B3F,  AGS.Extend,                ; Mn       ORIYA VOWEL SIGN I
        0x0B4D,  AGS.Extend,                ; Mn       ORIYA SIGN VIRAMA
        0x0B57,  AGS.Extend,                ; Mc       ORIYA AU LENGTH MARK
        0x0B82,  AGS.Extend,                ; Mn       TAMIL SIGN ANUSVARA
        0x0BBE,  AGS.Extend,                ; Mc       TAMIL VOWEL SIGN AA
        0x0BC0,  AGS.Extend,                ; Mn       TAMIL VOWEL SIGN II
        0x0BCD,  AGS.Extend,                ; Mn       TAMIL SIGN VIRAMA
        0x0BD7,  AGS.Extend,                ; Mc       TAMIL AU LENGTH MARK
        0x0C00,  AGS.Extend,                ; Mn       TELUGU SIGN COMBINING CANDRABINDU ABOVE
        0x0C04,  AGS.Extend,                ; Mn       TELUGU SIGN COMBINING ANUSVARA ABOVE
        0x0C3C,  AGS.Extend,                ; Mn       TELUGU SIGN NUKTA
        0x0C81,  AGS.Extend,                ; Mn       KANNADA SIGN CANDRABINDU
        0x0CBC,  AGS.Extend,                ; Mn       KANNADA SIGN NUKTA
        0x0CBF,  AGS.Extend,                ; Mn       KANNADA VOWEL SIGN I
        0x0CC0,  AGS.Extend,                ; Mc       KANNADA VOWEL SIGN II
        0x0CC2,  AGS.Extend,                ; Mc       KANNADA VOWEL SIGN UU
        0x0CC6,  AGS.Extend,                ; Mn       KANNADA VOWEL SIGN E
        0x0D3E,  AGS.Extend,                ; Mc       MALAYALAM VOWEL SIGN AA
        0x0D4D,  AGS.Extend,                ; Mn       MALAYALAM SIGN VIRAMA
        0x0D57,  AGS.Extend,                ; Mc       MALAYALAM AU LENGTH MARK
        0x0D81,  AGS.Extend,                ; Mn       SINHALA SIGN CANDRABINDU
        0x0DCA,  AGS.Extend,                ; Mn       SINHALA SIGN AL-LAKUNA
        0x0DCF,  AGS.Extend,                ; Mc       SINHALA VOWEL SIGN AELA-PILLA
        0x0DD6,  AGS.Extend,                ; Mn       SINHALA VOWEL SIGN DIGA PAA-PILLA
        0x0DDF,  AGS.Extend,                ; Mc       SINHALA VOWEL SIGN GAYANUKITTA
        0x0E31,  AGS.Extend,                ; Mn       THAI CHARACTER MAI HAN-AKAT
        0x0EB1,  AGS.Extend,                ; Mn       LAO VOWEL SIGN MAI KAN
        0x0F35,  AGS.Extend,                ; Mn       TIBETAN MARK NGAS BZUNG NYI ZLA
        0x0F37,  AGS.Extend,                ; Mn       TIBETAN MARK NGAS BZUNG SGOR RTAGS
        0x0F39,  AGS.Extend,                ; Mn       TIBETAN MARK TSA -PHRU
        0x0FC6,  AGS.Extend,                ; Mn       TIBETAN SYMBOL PADMA GDAN
        0x1082,  AGS.Extend,                ; Mn       MYANMAR CONSONANT SIGN SHAN MEDIAL WA
        0x108D,  AGS.Extend,                ; Mn       MYANMAR SIGN SHAN COUNCIL EMPHATIC TONE
        0x109D,  AGS.Extend,                ; Mn       MYANMAR VOWEL SIGN AITON AI
        0x1715,  AGS.Extend,                ; Mc       TAGALOG SIGN PAMUDPOD
        0x1734,  AGS.Extend,                ; Mc       HANUNOO SIGN PAMUDPOD
        0x17C6,  AGS.Extend,                ; Mn       KHMER SIGN NIKAHIT
        0x17DD,  AGS.Extend,                ; Mn       KHMER SIGN ATTHACAN
        0x180F,  AGS.Extend,                ; Mn       MONGOLIAN FREE VARIATION SELECTOR FOUR
        0x18A9,  AGS.Extend,                ; Mn       MONGOLIAN LETTER ALI GALI DAGALGA
        0x1932,  AGS.Extend,                ; Mn       LIMBU SMALL LETTER ANUSVARA
        0x1A1B,  AGS.Extend,                ; Mn       BUGINESE VOWEL SIGN AE
        0x1A56,  AGS.Extend,                ; Mn       TAI THAM CONSONANT SIGN MEDIAL LA
        0x1A60,  AGS.Extend,                ; Mn       TAI THAM SIGN SAKOT
        0x1A62,  AGS.Extend,                ; Mn       TAI THAM VOWEL SIGN MAI SAT
        0x1A7F,  AGS.Extend,                ; Mn       TAI THAM COMBINING CRYPTOGRAMMIC DOT
        0x1ABE,  AGS.Extend,                ; Me       COMBINING PARENTHESES OVERLAY
        0x1B34,  AGS.Extend,                ; Mn       BALINESE SIGN REREKAN
        0x1B35,  AGS.Extend,                ; Mc       BALINESE VOWEL SIGN TEDUNG
        0x1B3B,  AGS.Extend,                ; Mc       BALINESE VOWEL SIGN RA REPA TEDUNG
        0x1B3C,  AGS.Extend,                ; Mn       BALINESE VOWEL SIGN LA LENGA
        0x1B3D,  AGS.Extend,                ; Mc       BALINESE VOWEL SIGN LA LENGA TEDUNG
        0x1B42,  AGS.Extend,                ; Mn       BALINESE VOWEL SIGN PEPET
        0x1BAA,  AGS.Extend,                ; Mc       SUNDANESE SIGN PAMAAEH
        0x1BE6,  AGS.Extend,                ; Mn       BATAK SIGN TOMPI
        0x1BED,  AGS.Extend,                ; Mn       BATAK VOWEL SIGN KARO O
        0x1CED,  AGS.Extend,                ; Mn       VEDIC SIGN TIRYAK
        0x1CF4,  AGS.Extend,                ; Mn       VEDIC TONE CANDRA ABOVE
        0x200C,  AGS.Extend,                ; Cf       ZERO WIDTH NON-JOINER
        0x20E1,  AGS.Extend,                ; Mn       COMBINING LEFT RIGHT ARROW ABOVE
        0x2D7F,  AGS.Extend,                ; Mn       TIFINAGH CONSONANT JOINER
        0xA66F,  AGS.Extend,                ; Mn       COMBINING CYRILLIC VZMET
        0xA802,  AGS.Extend,                ; Mn       SYLOTI NAGRI SIGN DVISVARA
        0xA806,  AGS.Extend,                ; Mn       SYLOTI NAGRI SIGN HASANTA
        0xA80B,  AGS.Extend,                ; Mn       SYLOTI NAGRI SIGN ANUSVARA
        0xA82C,  AGS.Extend,                ; Mn       SYLOTI NAGRI SIGN ALTERNATE HASANTA
        0xA8FF,  AGS.Extend,                ; Mn       DEVANAGARI VOWEL SIGN AY
        0xA953,  AGS.Extend,                ; Mc       REJANG VIRAMA
        0xA9B3,  AGS.Extend,                ; Mn       JAVANESE SIGN CECAK TELU
        0xA9C0,  AGS.Extend,                ; Mc       JAVANESE PANGKON
        0xA9E5,  AGS.Extend,                ; Mn       MYANMAR SIGN SHAN SAW
        0xAA43,  AGS.Extend,                ; Mn       CHAM CONSONANT SIGN FINAL NG
        0xAA4C,  AGS.Extend,                ; Mn       CHAM CONSONANT SIGN FINAL M
        0xAA7C,  AGS.Extend,                ; Mn       MYANMAR SIGN TAI LAING TONE-2
        0xAAB0,  AGS.Extend,                ; Mn       TAI VIET MAI KANG
        0xAAC1,  AGS.Extend,                ; Mn       TAI VIET TONE MAI THO
        0xAAF6,  AGS.Extend,                ; Mn       MEETEI MAYEK VIRAMA
        0xABE5,  AGS.Extend,                ; Mn       MEETEI MAYEK VOWEL SIGN ANAP
        0xABE8,  AGS.Extend,                ; Mn       MEETEI MAYEK VOWEL SIGN UNAP
        0xABED,  AGS.Extend,                ; Mn       MEETEI MAYEK APUN IYEK
        0xFB1E,  AGS.Extend,                ; Mn       HEBREW POINT JUDEO-SPANISH VARIKA
        0x101FD, AGS.Extend,                ; Mn       PHAISTOS DISC SIGN COMBINING OBLIQUE STROKE
        0x102E0, AGS.Extend,                ; Mn       COPTIC EPACT THOUSANDS MARK
        0x10A3F, AGS.Extend,                ; Mn       KHAROSHTHI VIRAMA
        0x11001, AGS.Extend,                ; Mn       BRAHMI SIGN ANUSVARA
        0x11070, AGS.Extend,                ; Mn       BRAHMI SIGN OLD TAMIL VIRAMA
        0x110C2, AGS.Extend,                ; Mn       KAITHI VOWEL SIGN VOCALIC R
        0x11173, AGS.Extend,                ; Mn       MAHAJANI SIGN NUKTA
        0x111C0, AGS.Extend,                ; Mc       SHARADA SIGN VIRAMA
        0x111CF, AGS.Extend,                ; Mn       SHARADA SIGN INVERTED CANDRABINDU
        0x11234, AGS.Extend,                ; Mn       KHOJKI SIGN ANUSVARA
        0x11235, AGS.Extend,                ; Mc       KHOJKI SIGN VIRAMA
        0x1123E, AGS.Extend,                ; Mn       KHOJKI SIGN SUKUN
        0x11241, AGS.Extend,                ; Mn       KHOJKI VOWEL SIGN VOCALIC R
        0x112DF, AGS.Extend,                ; Mn       KHUDAWADI SIGN ANUSVARA
        0x1133E, AGS.Extend,                ; Mc       GRANTHA VOWEL SIGN AA
        0x11340, AGS.Extend,                ; Mn       GRANTHA VOWEL SIGN II
        0x1134D, AGS.Extend,                ; Mc       GRANTHA SIGN VIRAMA
        0x11357, AGS.Extend,                ; Mc       GRANTHA AU LENGTH MARK
        0x113B8, AGS.Extend,                ; Mc       TULU-TIGALARI VOWEL SIGN AA
        0x113C2, AGS.Extend,                ; Mc       TULU-TIGALARI VOWEL SIGN EE
        0x113C5, AGS.Extend,                ; Mc       TULU-TIGALARI VOWEL SIGN AI
        0x113CE, AGS.Extend,                ; Mn       TULU-TIGALARI SIGN VIRAMA
        0x113CF, AGS.Extend,                ; Mc       TULU-TIGALARI SIGN LOOPED VIRAMA
        0x113D0, AGS.Extend,                ; Mn       TULU-TIGALARI CONJOINER
        0x113D2, AGS.Extend,                ; Mn       TULU-TIGALARI GEMINATION MARK
        0x11446, AGS.Extend,                ; Mn       NEWA SIGN NUKTA
        0x1145E, AGS.Extend,                ; Mn       NEWA SANDHI MARK
        0x114B0, AGS.Extend,                ; Mc       TIRHUTA VOWEL SIGN AA
        0x114BA, AGS.Extend,                ; Mn       TIRHUTA VOWEL SIGN SHORT E
        0x114BD, AGS.Extend,                ; Mc       TIRHUTA VOWEL SIGN SHORT O
        0x115AF, AGS.Extend,                ; Mc       SIDDHAM VOWEL SIGN AA
        0x1163D, AGS.Extend,                ; Mn       MODI SIGN ANUSVARA
        0x116AB, AGS.Extend,                ; Mn       TAKRI SIGN ANUSVARA
        0x116AD, AGS.Extend,                ; Mn       TAKRI VOWEL SIGN AA
        0x116B6, AGS.Extend,                ; Mc       TAKRI SIGN VIRAMA
        0x116B7, AGS.Extend,                ; Mn       TAKRI SIGN NUKTA
        0x1171D, AGS.Extend,                ; Mn       AHOM CONSONANT SIGN MEDIAL LA
        0x1171F, AGS.Extend,                ; Mn       AHOM CONSONANT SIGN MEDIAL LIGATING RA
        0x11930, AGS.Extend,                ; Mc       DIVES AKURU VOWEL SIGN AA
        0x1193D, AGS.Extend,                ; Mc       DIVES AKURU SIGN HALANTA
        0x1193E, AGS.Extend,                ; Mn       DIVES AKURU VIRAMA
        0x11943, AGS.Extend,                ; Mn       DIVES AKURU SIGN NUKTA
        0x119E0, AGS.Extend,                ; Mn       NANDINAGARI SIGN VIRAMA
        0x11A47, AGS.Extend,                ; Mn       ZANABAZAR SQUARE SUBJOINER
        0x11B60, AGS.Extend,                ; Mn       SHARADA VOWEL SIGN OE
        0x11B66, AGS.Extend,                ; Mn       SHARADA VOWEL SIGN CANDRA E
        0x11C3F, AGS.Extend,                ; Mn       BHAIKSUKI SIGN VIRAMA
        0x11D3A, AGS.Extend,                ; Mn       MASARAM GONDI VOWEL SIGN E
        0x11D47, AGS.Extend,                ; Mn       MASARAM GONDI RA-KARA
        0x11D95, AGS.Extend,                ; Mn       GUNJALA GONDI SIGN ANUSVARA
        0x11D97, AGS.Extend,                ; Mn       GUNJALA GONDI VIRAMA
        0x11F40, AGS.Extend,                ; Mn       KAWI VOWEL SIGN EU
        0x11F41, AGS.Extend,                ; Mc       KAWI SIGN KILLER
        0x11F42, AGS.Extend,                ; Mn       KAWI CONJOINER
        0x11F5A, AGS.Extend,                ; Mn       KAWI SIGN NUKTA
        0x13440, AGS.Extend,                ; Mn       EGYPTIAN HIEROGLYPH MIRROR HORIZONTALLY
        0x16F4F, AGS.Extend,                ; Mn       MIAO SIGN CONSONANT MODIFIER BAR
        0x16FE4, AGS.Extend,                ; Mn       KHITAN SMALL SCRIPT FILLER
        0x1DA75, AGS.Extend,                ; Mn       SIGNWRITING UPPER BODY TILTING FROM HIP JOINTS
        0x1DA84, AGS.Extend,                ; Mn       SIGNWRITING LOCATION HEAD NECK
        0x1E08F, AGS.Extend,                ; Mn       COMBINING CYRILLIC SMALL LETTER BYELORUSSIAN-UKRAINIAN I
        0x1E2AE, AGS.Extend,                ; Mn       TOTO SIGN RISING TONE
        0x1E6E3, AGS.Extend,                ; Mn       TAI YO SIGN UE
        0x1E6E6, AGS.Extend,                ; Mn       TAI YO SIGN AU
        0x1E6F5, AGS.Extend,                ; Mn       TAI YO SIGN OM
        0x0903,  AGS.SpacingMark,           ; Mc       DEVANAGARI SIGN VISARGA
        0x093B,  AGS.SpacingMark,           ; Mc       DEVANAGARI VOWEL SIGN OOE
        0x0A03,  AGS.SpacingMark,           ; Mc       GURMUKHI SIGN VISARGA
        0x0A83,  AGS.SpacingMark,           ; Mc       GUJARATI SIGN VISARGA
        0x0AC9,  AGS.SpacingMark,           ; Mc       GUJARATI VOWEL SIGN CANDRA O
        0x0B40,  AGS.SpacingMark,           ; Mc       ORIYA VOWEL SIGN II
        0x0BBF,  AGS.SpacingMark,           ; Mc       TAMIL VOWEL SIGN I
        0x0CBE,  AGS.SpacingMark,           ; Mc       KANNADA VOWEL SIGN AA
        0x0CC1,  AGS.SpacingMark,           ; Mc       KANNADA VOWEL SIGN U
        0x0CF3,  AGS.SpacingMark,           ; Mc       KANNADA SIGN COMBINING ANUSVARA ABOVE RIGHT
        0x0E33,  AGS.SpacingMark,           ; Lo       THAI CHARACTER SARA AM
        0x0EB3,  AGS.SpacingMark,           ; Lo       LAO VOWEL SIGN AM
        0x0F7F,  AGS.SpacingMark,           ; Mc       TIBETAN SIGN RNAM BCAD
        0x1031,  AGS.SpacingMark,           ; Mc       MYANMAR VOWEL SIGN E
        0x1084,  AGS.SpacingMark,           ; Mc       MYANMAR VOWEL SIGN SHAN E
        0x17B6,  AGS.SpacingMark,           ; Mc       KHMER VOWEL SIGN AA
        0x1A55,  AGS.SpacingMark,           ; Mc       TAI THAM CONSONANT SIGN MEDIAL RA
        0x1A57,  AGS.SpacingMark,           ; Mc       TAI THAM CONSONANT SIGN LA TANG LAI
        0x1B04,  AGS.SpacingMark,           ; Mc       BALINESE SIGN BISAH
        0x1B82,  AGS.SpacingMark,           ; Mc       SUNDANESE SIGN PANGWISAD
        0x1BA1,  AGS.SpacingMark,           ; Mc       SUNDANESE CONSONANT SIGN PAMINGKAL
        0x1BE7,  AGS.SpacingMark,           ; Mc       BATAK VOWEL SIGN E
        0x1BEE,  AGS.SpacingMark,           ; Mc       BATAK VOWEL SIGN U
        0x1CE1,  AGS.SpacingMark,           ; Mc       VEDIC TONE ATHARVAVEDIC INDEPENDENT SVARITA
        0x1CF7,  AGS.SpacingMark,           ; Mc       VEDIC SIGN ATIKRAMA
        0xA827,  AGS.SpacingMark,           ; Mc       SYLOTI NAGRI VOWEL SIGN OO
        0xA952,  AGS.SpacingMark,           ; Mc       REJANG CONSONANT SIGN H
        0xA983,  AGS.SpacingMark,           ; Mc       JAVANESE SIGN WIGNYAN
        0xAA4D,  AGS.SpacingMark,           ; Mc       CHAM CONSONANT SIGN FINAL H
    )
    static CodeSinglets2 := Map(
        0xAAEB,  AGS.SpacingMark,           ; Mc       MEETEI MAYEK VOWEL SIGN II
        0xAAF5,  AGS.SpacingMark,           ; Mc       MEETEI MAYEK VOWEL SIGN VISARGA
        0xABEC,  AGS.SpacingMark,           ; Mc       MEETEI MAYEK LUM IYEK
        0x11000, AGS.SpacingMark,           ; Mc       BRAHMI SIGN CANDRABINDU
        0x11002, AGS.SpacingMark,           ; Mc       BRAHMI SIGN VISARGA
        0x11082, AGS.SpacingMark,           ; Mc       KAITHI SIGN VISARGA
        0x1112C, AGS.SpacingMark,           ; Mc       CHAKMA VOWEL SIGN E
        0x11182, AGS.SpacingMark,           ; Mc       SHARADA SIGN VISARGA
        0x111BF, AGS.SpacingMark,           ; Mc       SHARADA VOWEL SIGN AU
        0x111CE, AGS.SpacingMark,           ; Mc       SHARADA VOWEL SIGN PRISHTHAMATRA E
        0x1133F, AGS.SpacingMark,           ; Mc       GRANTHA VOWEL SIGN I
        0x113CA, AGS.SpacingMark,           ; Mc       TULU-TIGALARI SIGN CANDRA ANUNASIKA
        0x11445, AGS.SpacingMark,           ; Mc       NEWA SIGN VISARGA
        0x114B9, AGS.SpacingMark,           ; Mc       TIRHUTA VOWEL SIGN E
        0x114BE, AGS.SpacingMark,           ; Mc       TIRHUTA VOWEL SIGN AU
        0x114C1, AGS.SpacingMark,           ; Mc       TIRHUTA SIGN VISARGA
        0x115BE, AGS.SpacingMark,           ; Mc       SIDDHAM SIGN VISARGA
        0x1163E, AGS.SpacingMark,           ; Mc       MODI SIGN VISARGA
        0x116AC, AGS.SpacingMark,           ; Mc       TAKRI SIGN VISARGA
        0x1171E, AGS.SpacingMark,           ; Mc       AHOM CONSONANT SIGN MEDIAL RA
        0x11726, AGS.SpacingMark,           ; Mc       AHOM VOWEL SIGN E
        0x11838, AGS.SpacingMark,           ; Mc       DOGRA SIGN VISARGA
        0x11940, AGS.SpacingMark,           ; Mc       DIVES AKURU MEDIAL YA
        0x11942, AGS.SpacingMark,           ; Mc       DIVES AKURU MEDIAL RA
        0x119E4, AGS.SpacingMark,           ; Mc       NANDINAGARI VOWEL SIGN PRISHTHAMATRA E
        0x11A39, AGS.SpacingMark,           ; Mc       ZANABAZAR SQUARE SIGN VISARGA
        0x11A97, AGS.SpacingMark,           ; Mc       SOYOMBO SIGN VISARGA
        0x11B61, AGS.SpacingMark,           ; Mc       SHARADA VOWEL SIGN OOE
        0x11B65, AGS.SpacingMark,           ; Mc       SHARADA VOWEL SIGN SHORT O
        0x11B67, AGS.SpacingMark,           ; Mc       SHARADA VOWEL SIGN CANDRA O
        0x11C2F, AGS.SpacingMark,           ; Mc       BHAIKSUKI VOWEL SIGN AA
        0x11C3E, AGS.SpacingMark,           ; Mc       BHAIKSUKI SIGN VISARGA
        0x11CA9, AGS.SpacingMark,           ; Mc       MARCHEN SUBJOINED LETTER YA
        0x11CB1, AGS.SpacingMark,           ; Mc       MARCHEN VOWEL SIGN I
        0x11CB4, AGS.SpacingMark,           ; Mc       MARCHEN VOWEL SIGN O
        0x11D96, AGS.SpacingMark,           ; Mc       GUNJALA GONDI SIGN VISARGA
        0x11F03, AGS.SpacingMark,           ; Mc       KAWI SIGN VISARGA
        0x16D63, AGS.V,                     ; Lo       KIRAT RAI VOWEL SIGN AA
        0xAC00,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GA
        0xAC1C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GAE
        0xAC38,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GYA
        0xAC54,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GYAE
        0xAC70,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GEO
        0xAC8C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GE
        0xACA8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GYEO
        0xACC4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GYE
        0xACE0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GO
        0xACFC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GWA
        0xAD18,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GWAE
        0xAD34,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GOE
        0xAD50,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GYO
        0xAD6C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GU
        0xAD88,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GWEO
        0xADA4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GWE
        0xADC0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GWI
        0xADDC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GYU
        0xADF8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GEU
        0xAE14,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GYI
        0xAE30,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GI
        0xAE4C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GGA
        0xAE68,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GGAE
        0xAE84,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GGYA
        0xAEA0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GGYAE
        0xAEBC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GGEO
        0xAED8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GGE
        0xAEF4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GGYEO
        0xAF10,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GGYE
        0xAF2C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GGO
        0xAF48,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GGWA
        0xAF64,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GGWAE
        0xAF80,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GGOE
        0xAF9C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GGYO
        0xAFB8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GGU
        0xAFD4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GGWEO
        0xAFF0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GGWE
        0xB00C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GGWI
        0xB028,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GGYU
        0xB044,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GGEU
        0xB060,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GGYI
        0xB07C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE GGI
        0xB098,  AGS.LV,                    ; Lo       HANGUL SYLLABLE NA
        0xB0B4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE NAE
        0xB0D0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE NYA
        0xB0EC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE NYAE
        0xB108,  AGS.LV,                    ; Lo       HANGUL SYLLABLE NEO
        0xB124,  AGS.LV,                    ; Lo       HANGUL SYLLABLE NE
        0xB140,  AGS.LV,                    ; Lo       HANGUL SYLLABLE NYEO
        0xB15C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE NYE
        0xB178,  AGS.LV,                    ; Lo       HANGUL SYLLABLE NO
        0xB194,  AGS.LV,                    ; Lo       HANGUL SYLLABLE NWA
        0xB1B0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE NWAE
        0xB1CC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE NOE
        0xB1E8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE NYO
        0xB204,  AGS.LV,                    ; Lo       HANGUL SYLLABLE NU
        0xB220,  AGS.LV,                    ; Lo       HANGUL SYLLABLE NWEO
        0xB23C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE NWE
        0xB258,  AGS.LV,                    ; Lo       HANGUL SYLLABLE NWI
        0xB274,  AGS.LV,                    ; Lo       HANGUL SYLLABLE NYU
        0xB290,  AGS.LV,                    ; Lo       HANGUL SYLLABLE NEU
        0xB2AC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE NYI
        0xB2C8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE NI
        0xB2E4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DA
        0xB300,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DAE
        0xB31C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DYA
        0xB338,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DYAE
        0xB354,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DEO
        0xB370,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DE
        0xB38C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DYEO
        0xB3A8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DYE
        0xB3C4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DO
        0xB3E0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DWA
        0xB3FC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DWAE
        0xB418,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DOE
        0xB434,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DYO
        0xB450,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DU
        0xB46C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DWEO
        0xB488,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DWE
        0xB4A4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DWI
        0xB4C0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DYU
        0xB4DC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DEU
        0xB4F8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DYI
        0xB514,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DI
        0xB530,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DDA
        0xB54C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DDAE
        0xB568,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DDYA
        0xB584,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DDYAE
        0xB5A0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DDEO
        0xB5BC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DDE
        0xB5D8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DDYEO
        0xB5F4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DDYE
        0xB610,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DDO
        0xB62C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DDWA
        0xB648,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DDWAE
        0xB664,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DDOE
        0xB680,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DDYO
        0xB69C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DDU
        0xB6B8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DDWEO
        0xB6D4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DDWE
        0xB6F0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DDWI
        0xB70C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DDYU
        0xB728,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DDEU
        0xB744,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DDYI
        0xB760,  AGS.LV,                    ; Lo       HANGUL SYLLABLE DDI
        0xB77C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE RA
        0xB798,  AGS.LV,                    ; Lo       HANGUL SYLLABLE RAE
        0xB7B4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE RYA
        0xB7D0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE RYAE
        0xB7EC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE REO
        0xB808,  AGS.LV,                    ; Lo       HANGUL SYLLABLE RE
        0xB824,  AGS.LV,                    ; Lo       HANGUL SYLLABLE RYEO
        0xB840,  AGS.LV,                    ; Lo       HANGUL SYLLABLE RYE
        0xB85C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE RO
        0xB878,  AGS.LV,                    ; Lo       HANGUL SYLLABLE RWA
        0xB894,  AGS.LV,                    ; Lo       HANGUL SYLLABLE RWAE
        0xB8B0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE ROE
        0xB8CC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE RYO
        0xB8E8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE RU
        0xB904,  AGS.LV,                    ; Lo       HANGUL SYLLABLE RWEO
        0xB920,  AGS.LV,                    ; Lo       HANGUL SYLLABLE RWE
        0xB93C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE RWI
        0xB958,  AGS.LV,                    ; Lo       HANGUL SYLLABLE RYU
        0xB974,  AGS.LV,                    ; Lo       HANGUL SYLLABLE REU
        0xB990,  AGS.LV,                    ; Lo       HANGUL SYLLABLE RYI
        0xB9AC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE RI
        0xB9C8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE MA
        0xB9E4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE MAE
        0xBA00,  AGS.LV,                    ; Lo       HANGUL SYLLABLE MYA
        0xBA1C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE MYAE
        0xBA38,  AGS.LV,                    ; Lo       HANGUL SYLLABLE MEO
        0xBA54,  AGS.LV,                    ; Lo       HANGUL SYLLABLE ME
        0xBA70,  AGS.LV,                    ; Lo       HANGUL SYLLABLE MYEO
        0xBA8C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE MYE
        0xBAA8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE MO
        0xBAC4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE MWA
        0xBAE0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE MWAE
        0xBAFC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE MOE
        0xBB18,  AGS.LV,                    ; Lo       HANGUL SYLLABLE MYO
        0xBB34,  AGS.LV,                    ; Lo       HANGUL SYLLABLE MU
        0xBB50,  AGS.LV,                    ; Lo       HANGUL SYLLABLE MWEO
        0xBB6C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE MWE
        0xBB88,  AGS.LV,                    ; Lo       HANGUL SYLLABLE MWI
        0xBBA4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE MYU
        0xBBC0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE MEU
        0xBBDC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE MYI
        0xBBF8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE MI
        0xBC14,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BA
        0xBC30,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BAE
        0xBC4C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BYA
        0xBC68,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BYAE
        0xBC84,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BEO
        0xBCA0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BE
        0xBCBC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BYEO
        0xBCD8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BYE
        0xBCF4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BO
        0xBD10,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BWA
        0xBD2C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BWAE
        0xBD48,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BOE
        0xBD64,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BYO
        0xBD80,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BU
        0xBD9C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BWEO
        0xBDB8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BWE
        0xBDD4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BWI
        0xBDF0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BYU
        0xBE0C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BEU
        0xBE28,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BYI
        0xBE44,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BI
        0xBE60,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BBA
        0xBE7C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BBAE
        0xBE98,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BBYA
        0xBEB4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BBYAE
        0xBED0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BBEO
        0xBEEC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BBE
        0xBF08,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BBYEO
        0xBF24,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BBYE
        0xBF40,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BBO
        0xBF5C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BBWA
        0xBF78,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BBWAE
        0xBF94,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BBOE
        0xBFB0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BBYO
        0xBFCC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BBU
    )
    static CodeSinglets3 := Map(
        0xBFE8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BBWEO
        0xC004,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BBWE
        0xC020,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BBWI
        0xC03C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BBYU
        0xC058,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BBEU
        0xC074,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BBYI
        0xC090,  AGS.LV,                    ; Lo       HANGUL SYLLABLE BBI
        0xC0AC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SA
        0xC0C8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SAE
        0xC0E4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SYA
        0xC100,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SYAE
        0xC11C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SEO
        0xC138,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SE
        0xC154,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SYEO
        0xC170,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SYE
        0xC18C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SO
        0xC1A8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SWA
        0xC1C4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SWAE
        0xC1E0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SOE
        0xC1FC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SYO
        0xC218,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SU
        0xC234,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SWEO
        0xC250,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SWE
        0xC26C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SWI
        0xC288,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SYU
        0xC2A4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SEU
        0xC2C0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SYI
        0xC2DC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SI
        0xC2F8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SSA
        0xC314,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SSAE
        0xC330,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SSYA
        0xC34C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SSYAE
        0xC368,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SSEO
        0xC384,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SSE
        0xC3A0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SSYEO
        0xC3BC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SSYE
        0xC3D8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SSO
        0xC3F4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SSWA
        0xC410,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SSWAE
        0xC42C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SSOE
        0xC448,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SSYO
        0xC464,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SSU
        0xC480,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SSWEO
        0xC49C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SSWE
        0xC4B8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SSWI
        0xC4D4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SSYU
        0xC4F0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SSEU
        0xC50C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SSYI
        0xC528,  AGS.LV,                    ; Lo       HANGUL SYLLABLE SSI
        0xC544,  AGS.LV,                    ; Lo       HANGUL SYLLABLE A
        0xC560,  AGS.LV,                    ; Lo       HANGUL SYLLABLE AE
        0xC57C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE YA
        0xC598,  AGS.LV,                    ; Lo       HANGUL SYLLABLE YAE
        0xC5B4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE EO
        0xC5D0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE E
        0xC5EC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE YEO
        0xC608,  AGS.LV,                    ; Lo       HANGUL SYLLABLE YE
        0xC624,  AGS.LV,                    ; Lo       HANGUL SYLLABLE O
        0xC640,  AGS.LV,                    ; Lo       HANGUL SYLLABLE WA
        0xC65C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE WAE
        0xC678,  AGS.LV,                    ; Lo       HANGUL SYLLABLE OE
        0xC694,  AGS.LV,                    ; Lo       HANGUL SYLLABLE YO
        0xC6B0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE U
        0xC6CC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE WEO
        0xC6E8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE WE
        0xC704,  AGS.LV,                    ; Lo       HANGUL SYLLABLE WI
        0xC720,  AGS.LV,                    ; Lo       HANGUL SYLLABLE YU
        0xC73C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE EU
        0xC758,  AGS.LV,                    ; Lo       HANGUL SYLLABLE YI
        0xC774,  AGS.LV,                    ; Lo       HANGUL SYLLABLE I
        0xC790,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JA
        0xC7AC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JAE
        0xC7C8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JYA
        0xC7E4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JYAE
        0xC800,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JEO
        0xC81C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JE
        0xC838,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JYEO
        0xC854,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JYE
        0xC870,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JO
        0xC88C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JWA
        0xC8A8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JWAE
        0xC8C4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JOE
        0xC8E0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JYO
        0xC8FC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JU
        0xC918,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JWEO
        0xC934,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JWE
        0xC950,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JWI
        0xC96C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JYU
        0xC988,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JEU
        0xC9A4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JYI
        0xC9C0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JI
        0xC9DC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JJA
        0xC9F8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JJAE
        0xCA14,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JJYA
        0xCA30,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JJYAE
        0xCA4C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JJEO
        0xCA68,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JJE
        0xCA84,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JJYEO
        0xCAA0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JJYE
        0xCABC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JJO
        0xCAD8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JJWA
        0xCAF4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JJWAE
        0xCB10,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JJOE
        0xCB2C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JJYO
        0xCB48,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JJU
        0xCB64,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JJWEO
        0xCB80,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JJWE
        0xCB9C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JJWI
        0xCBB8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JJYU
        0xCBD4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JJEU
        0xCBF0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JJYI
        0xCC0C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE JJI
        0xCC28,  AGS.LV,                    ; Lo       HANGUL SYLLABLE CA
        0xCC44,  AGS.LV,                    ; Lo       HANGUL SYLLABLE CAE
        0xCC60,  AGS.LV,                    ; Lo       HANGUL SYLLABLE CYA
        0xCC7C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE CYAE
        0xCC98,  AGS.LV,                    ; Lo       HANGUL SYLLABLE CEO
        0xCCB4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE CE
        0xCCD0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE CYEO
        0xCCEC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE CYE
        0xCD08,  AGS.LV,                    ; Lo       HANGUL SYLLABLE CO
        0xCD24,  AGS.LV,                    ; Lo       HANGUL SYLLABLE CWA
        0xCD40,  AGS.LV,                    ; Lo       HANGUL SYLLABLE CWAE
        0xCD5C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE COE
        0xCD78,  AGS.LV,                    ; Lo       HANGUL SYLLABLE CYO
        0xCD94,  AGS.LV,                    ; Lo       HANGUL SYLLABLE CU
        0xCDB0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE CWEO
        0xCDCC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE CWE
        0xCDE8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE CWI
        0xCE04,  AGS.LV,                    ; Lo       HANGUL SYLLABLE CYU
        0xCE20,  AGS.LV,                    ; Lo       HANGUL SYLLABLE CEU
        0xCE3C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE CYI
        0xCE58,  AGS.LV,                    ; Lo       HANGUL SYLLABLE CI
        0xCE74,  AGS.LV,                    ; Lo       HANGUL SYLLABLE KA
        0xCE90,  AGS.LV,                    ; Lo       HANGUL SYLLABLE KAE
        0xCEAC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE KYA
        0xCEC8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE KYAE
        0xCEE4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE KEO
        0xCF00,  AGS.LV,                    ; Lo       HANGUL SYLLABLE KE
        0xCF1C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE KYEO
        0xCF38,  AGS.LV,                    ; Lo       HANGUL SYLLABLE KYE
        0xCF54,  AGS.LV,                    ; Lo       HANGUL SYLLABLE KO
        0xCF70,  AGS.LV,                    ; Lo       HANGUL SYLLABLE KWA
        0xCF8C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE KWAE
        0xCFA8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE KOE
        0xCFC4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE KYO
        0xCFE0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE KU
        0xCFFC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE KWEO
        0xD018,  AGS.LV,                    ; Lo       HANGUL SYLLABLE KWE
        0xD034,  AGS.LV,                    ; Lo       HANGUL SYLLABLE KWI
        0xD050,  AGS.LV,                    ; Lo       HANGUL SYLLABLE KYU
        0xD06C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE KEU
        0xD088,  AGS.LV,                    ; Lo       HANGUL SYLLABLE KYI
        0xD0A4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE KI
        0xD0C0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE TA
        0xD0DC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE TAE
        0xD0F8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE TYA
        0xD114,  AGS.LV,                    ; Lo       HANGUL SYLLABLE TYAE
        0xD130,  AGS.LV,                    ; Lo       HANGUL SYLLABLE TEO
        0xD14C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE TE
        0xD168,  AGS.LV,                    ; Lo       HANGUL SYLLABLE TYEO
        0xD184,  AGS.LV,                    ; Lo       HANGUL SYLLABLE TYE
        0xD1A0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE TO
        0xD1BC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE TWA
        0xD1D8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE TWAE
        0xD1F4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE TOE
        0xD210,  AGS.LV,                    ; Lo       HANGUL SYLLABLE TYO
        0xD22C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE TU
        0xD248,  AGS.LV,                    ; Lo       HANGUL SYLLABLE TWEO
        0xD264,  AGS.LV,                    ; Lo       HANGUL SYLLABLE TWE
        0xD280,  AGS.LV,                    ; Lo       HANGUL SYLLABLE TWI
        0xD29C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE TYU
        0xD2B8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE TEU
        0xD2D4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE TYI
        0xD2F0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE TI
        0xD30C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE PA
        0xD328,  AGS.LV,                    ; Lo       HANGUL SYLLABLE PAE
        0xD344,  AGS.LV,                    ; Lo       HANGUL SYLLABLE PYA
        0xD360,  AGS.LV,                    ; Lo       HANGUL SYLLABLE PYAE
        0xD37C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE PEO
        0xD398,  AGS.LV,                    ; Lo       HANGUL SYLLABLE PE
        0xD3B4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE PYEO
        0xD3D0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE PYE
        0xD3EC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE PO
        0xD408,  AGS.LV,                    ; Lo       HANGUL SYLLABLE PWA
        0xD424,  AGS.LV,                    ; Lo       HANGUL SYLLABLE PWAE
        0xD440,  AGS.LV,                    ; Lo       HANGUL SYLLABLE POE
        0xD45C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE PYO
        0xD478,  AGS.LV,                    ; Lo       HANGUL SYLLABLE PU
        0xD494,  AGS.LV,                    ; Lo       HANGUL SYLLABLE PWEO
        0xD4B0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE PWE
        0xD4CC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE PWI
        0xD4E8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE PYU
        0xD504,  AGS.LV,                    ; Lo       HANGUL SYLLABLE PEU
        0xD520,  AGS.LV,                    ; Lo       HANGUL SYLLABLE PYI
        0xD53C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE PI
        0xD558,  AGS.LV,                    ; Lo       HANGUL SYLLABLE HA
        0xD574,  AGS.LV,                    ; Lo       HANGUL SYLLABLE HAE
        0xD590,  AGS.LV,                    ; Lo       HANGUL SYLLABLE HYA
        0xD5AC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE HYAE
        0xD5C8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE HEO
        0xD5E4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE HE
        0xD600,  AGS.LV,                    ; Lo       HANGUL SYLLABLE HYEO
        0xD61C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE HYE
        0xD638,  AGS.LV,                    ; Lo       HANGUL SYLLABLE HO
        0xD654,  AGS.LV,                    ; Lo       HANGUL SYLLABLE HWA
        0xD670,  AGS.LV,                    ; Lo       HANGUL SYLLABLE HWAE
        0xD68C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE HOE
        0xD6A8,  AGS.LV,                    ; Lo       HANGUL SYLLABLE HYO
        0xD6C4,  AGS.LV,                    ; Lo       HANGUL SYLLABLE HU
        0xD6E0,  AGS.LV,                    ; Lo       HANGUL SYLLABLE HWEO
        0xD6FC,  AGS.LV,                    ; Lo       HANGUL SYLLABLE HWE
        0xD718,  AGS.LV,                    ; Lo       HANGUL SYLLABLE HWI
        0xD734,  AGS.LV,                    ; Lo       HANGUL SYLLABLE HYU
        0xD750,  AGS.LV,                    ; Lo       HANGUL SYLLABLE HEU
        0xD76C,  AGS.LV,                    ; Lo       HANGUL SYLLABLE HYI
        0xD788,  AGS.LV,                    ; Lo       HANGUL SYLLABLE HI
        0x200D,  AGS.ZWJ,                   ; Cf       ZERO WIDTH JOINER
    )
    static CodeSinglets4 := Map(
        0x00A9,  AGS.Extended_Pictographic, ; E0.6   [1] (©️)       copyright
        0x00AE,  AGS.Extended_Pictographic, ; E0.6   [1] (®️)       registered
        0x203C,  AGS.Extended_Pictographic, ; E0.6   [1] (‼️)       double exclamation mark
        0x2049,  AGS.Extended_Pictographic, ; E0.6   [1] (⁉️)       exclamation question mark
        0x2122,  AGS.Extended_Pictographic, ; E0.6   [1] (™️)       trade mark
        0x2139,  AGS.Extended_Pictographic, ; E0.6   [1] (ℹ️)       information
        0x2328,  AGS.Extended_Pictographic, ; E1.0   [1] (⌨️)       keyboard
        0x23CF,  AGS.Extended_Pictographic, ; E1.0   [1] (⏏️)       eject button
        0x23EF,  AGS.Extended_Pictographic, ; E1.0   [1] (⏯️)       play or pause button
        0x23F0,  AGS.Extended_Pictographic, ; E0.6   [1] (⏰)       alarm clock
        0x23F3,  AGS.Extended_Pictographic, ; E0.6   [1] (⏳)       hourglass not done
        0x24C2,  AGS.Extended_Pictographic, ; E0.6   [1] (Ⓜ️)       circled M
        0x25B6,  AGS.Extended_Pictographic, ; E0.6   [1] (▶️)       play button
        0x25C0,  AGS.Extended_Pictographic, ; E0.6   [1] (◀️)       reverse button
        0x2604,  AGS.Extended_Pictographic, ; E1.0   [1] (☄️)       comet
        0x260E,  AGS.Extended_Pictographic, ; E0.6   [1] (☎️)       telephone
        0x2611,  AGS.Extended_Pictographic, ; E0.6   [1] (☑️)       check box with check
        0x2618,  AGS.Extended_Pictographic, ; E1.0   [1] (☘️)       shamrock
        0x261D,  AGS.Extended_Pictographic, ; E0.6   [1] (☝️)       index pointing up
        0x2620,  AGS.Extended_Pictographic, ; E1.0   [1] (☠️)       skull and crossbones
        0x2626,  AGS.Extended_Pictographic, ; E1.0   [1] (☦️)       orthodox cross
        0x262A,  AGS.Extended_Pictographic, ; E0.7   [1] (☪️)       star and crescent
        0x262E,  AGS.Extended_Pictographic, ; E1.0   [1] (☮️)       peace symbol
        0x262F,  AGS.Extended_Pictographic, ; E0.7   [1] (☯️)       yin yang
        0x263A,  AGS.Extended_Pictographic, ; E0.6   [1] (☺️)       smiling face
        0x2640,  AGS.Extended_Pictographic, ; E4.0   [1] (♀️)       female sign
        0x2642,  AGS.Extended_Pictographic, ; E4.0   [1] (♂️)       male sign
        0x265F,  AGS.Extended_Pictographic, ; E11.0  [1] (♟️)       chess pawn
        0x2660,  AGS.Extended_Pictographic, ; E0.6   [1] (♠️)       spade suit
        0x2663,  AGS.Extended_Pictographic, ; E0.6   [1] (♣️)       club suit
        0x2668,  AGS.Extended_Pictographic, ; E0.6   [1] (♨️)       hot springs
        0x267B,  AGS.Extended_Pictographic, ; E0.6   [1] (♻️)       recycling symbol
        0x267E,  AGS.Extended_Pictographic, ; E11.0  [1] (♾️)       infinity
        0x267F,  AGS.Extended_Pictographic, ; E0.6   [1] (♿)       wheelchair symbol
        0x2692,  AGS.Extended_Pictographic, ; E1.0   [1] (⚒️)       hammer and pick
        0x2693,  AGS.Extended_Pictographic, ; E0.6   [1] (⚓)       anchor
        0x2694,  AGS.Extended_Pictographic, ; E1.0   [1] (⚔️)       crossed swords
        0x2695,  AGS.Extended_Pictographic, ; E4.0   [1] (⚕️)       medical symbol
        0x2699,  AGS.Extended_Pictographic, ; E1.0   [1] (⚙️)       gear
        0x26A7,  AGS.Extended_Pictographic, ; E13.0  [1] (⚧️)       transgender symbol
        0x26C8,  AGS.Extended_Pictographic, ; E0.7   [1] (⛈️)       cloud with lightning and rain
        0x26CE,  AGS.Extended_Pictographic, ; E0.6   [1] (⛎)       Ophiuchus
        0x26CF,  AGS.Extended_Pictographic, ; E0.7   [1] (⛏️)       pick
        0x26D1,  AGS.Extended_Pictographic, ; E0.7   [1] (⛑️)       rescue worker’s helmet
        0x26D3,  AGS.Extended_Pictographic, ; E0.7   [1] (⛓️)       chains
        0x26D4,  AGS.Extended_Pictographic, ; E0.6   [1] (⛔)       no entry
        0x26E9,  AGS.Extended_Pictographic, ; E0.7   [1] (⛩️)       shinto shrine
        0x26EA,  AGS.Extended_Pictographic, ; E0.6   [1] (⛪)       church
        0x26F4,  AGS.Extended_Pictographic, ; E0.7   [1] (⛴️)       ferry
        0x26F5,  AGS.Extended_Pictographic, ; E0.6   [1] (⛵)       sailboat
        0x26FA,  AGS.Extended_Pictographic, ; E0.6   [1] (⛺)       tent
        0x26FD,  AGS.Extended_Pictographic, ; E0.6   [1] (⛽)       fuel pump
        0x2702,  AGS.Extended_Pictographic, ; E0.6   [1] (✂️)       scissors
        0x2705,  AGS.Extended_Pictographic, ; E0.6   [1] (✅)       check mark button
        0x270D,  AGS.Extended_Pictographic, ; E0.7   [1] (✍️)       writing hand
        0x270F,  AGS.Extended_Pictographic, ; E0.6   [1] (✏️)       pencil
        0x2712,  AGS.Extended_Pictographic, ; E0.6   [1] (✒️)       black nib
        0x2714,  AGS.Extended_Pictographic, ; E0.6   [1] (✔️)       check mark
        0x2716,  AGS.Extended_Pictographic, ; E0.6   [1] (✖️)       multiply
        0x271D,  AGS.Extended_Pictographic, ; E0.7   [1] (✝️)       latin cross
        0x2721,  AGS.Extended_Pictographic, ; E0.7   [1] (✡️)       star of David
        0x2728,  AGS.Extended_Pictographic, ; E0.6   [1] (✨)       sparkles
        0x2744,  AGS.Extended_Pictographic, ; E0.6   [1] (❄️)       snowflake
        0x2747,  AGS.Extended_Pictographic, ; E0.6   [1] (❇️)       sparkle
        0x274C,  AGS.Extended_Pictographic, ; E0.6   [1] (❌)       cross mark
        0x274E,  AGS.Extended_Pictographic, ; E0.6   [1] (❎)       cross mark button
        0x2757,  AGS.Extended_Pictographic, ; E0.6   [1] (❗)       red exclamation mark
        0x2763,  AGS.Extended_Pictographic, ; E1.0   [1] (❣️)       heart exclamation
        0x2764,  AGS.Extended_Pictographic, ; E0.6   [1] (❤️)       red heart
        0x27A1,  AGS.Extended_Pictographic, ; E0.6   [1] (➡️)       right arrow
        0x27B0,  AGS.Extended_Pictographic, ; E0.6   [1] (➰)       curly loop
        0x27BF,  AGS.Extended_Pictographic, ; E1.0   [1] (➿)       double curly loop
        0x2B50,  AGS.Extended_Pictographic, ; E0.6   [1] (⭐)       star
        0x2B55,  AGS.Extended_Pictographic, ; E0.6   [1] (⭕)       hollow red circle
        0x3030,  AGS.Extended_Pictographic, ; E0.6   [1] (〰️)       wavy dash
        0x303D,  AGS.Extended_Pictographic, ; E0.6   [1] (〽️)       part alternation mark
        0x3297,  AGS.Extended_Pictographic, ; E0.6   [1] (㊗️)       Japanese “congratulations” button
        0x3299,  AGS.Extended_Pictographic, ; E0.6   [1] (㊙️)       Japanese “secret” button
        0x1F004, AGS.Extended_Pictographic, ; E0.6   [1] (🀄)       mahjong red dragon
        0x1F0C0, AGS.Extended_Pictographic, ; E0.0   [1] (🃀)       <reserved-1F0C0>
        0x1F0CF, AGS.Extended_Pictographic, ; E0.6   [1] (🃏)       joker
        0x1F0D0, AGS.Extended_Pictographic, ; E0.0   [1] (🃐)       <reserved-1F0D0>
        0x1F18E, AGS.Extended_Pictographic, ; E0.6   [1] (🆎)       AB button (blood type)
        0x1F21A, AGS.Extended_Pictographic, ; E0.6   [1] (🈚)       Japanese “free of charge” button
        0x1F22F, AGS.Extended_Pictographic, ; E0.6   [1] (🈯)       Japanese “reserved” button
        0x1F30F, AGS.Extended_Pictographic, ; E0.6   [1] (🌏)       globe showing Asia-Australia
        0x1F310, AGS.Extended_Pictographic, ; E1.0   [1] (🌐)       globe with meridians
        0x1F311, AGS.Extended_Pictographic, ; E0.6   [1] (🌑)       new moon
        0x1F312, AGS.Extended_Pictographic, ; E1.0   [1] (🌒)       waxing crescent moon
        0x1F319, AGS.Extended_Pictographic, ; E0.6   [1] (🌙)       crescent moon
        0x1F31A, AGS.Extended_Pictographic, ; E1.0   [1] (🌚)       new moon face
        0x1F31B, AGS.Extended_Pictographic, ; E0.6   [1] (🌛)       first quarter moon face
        0x1F31C, AGS.Extended_Pictographic, ; E0.7   [1] (🌜)       last quarter moon face
        0x1F321, AGS.Extended_Pictographic, ; E0.7   [1] (🌡️)       thermometer
        0x1F336, AGS.Extended_Pictographic, ; E0.7   [1] (🌶️)       hot pepper
        0x1F34B, AGS.Extended_Pictographic, ; E1.0   [1] (🍋)       lemon
        0x1F350, AGS.Extended_Pictographic, ; E1.0   [1] (🍐)       pear
        0x1F37C, AGS.Extended_Pictographic, ; E1.0   [1] (🍼)       baby bottle
        0x1F37D, AGS.Extended_Pictographic, ; E0.7   [1] (🍽️)       fork and knife with plate
        0x1F3C5, AGS.Extended_Pictographic, ; E1.0   [1] (🏅)       sports medal
        0x1F3C6, AGS.Extended_Pictographic, ; E0.6   [1] (🏆)       trophy
        0x1F3C7, AGS.Extended_Pictographic, ; E1.0   [1] (🏇)       horse racing
        0x1F3C8, AGS.Extended_Pictographic, ; E0.6   [1] (🏈)       american football
        0x1F3C9, AGS.Extended_Pictographic, ; E1.0   [1] (🏉)       rugby football
        0x1F3CA, AGS.Extended_Pictographic, ; E0.6   [1] (🏊)       person swimming
        0x1F3E4, AGS.Extended_Pictographic, ; E1.0   [1] (🏤)       post office
        0x1F3F3, AGS.Extended_Pictographic, ; E0.7   [1] (🏳️)       white flag
        0x1F3F4, AGS.Extended_Pictographic, ; E1.0   [1] (🏴)       black flag
        0x1F3F5, AGS.Extended_Pictographic, ; E0.7   [1] (🏵️)       rosette
        0x1F3F7, AGS.Extended_Pictographic, ; E0.7   [1] (🏷️)       label
        0x1F408, AGS.Extended_Pictographic, ; E0.7   [1] (🐈)       cat
        0x1F413, AGS.Extended_Pictographic, ; E1.0   [1] (🐓)       rooster
        0x1F414, AGS.Extended_Pictographic, ; E0.6   [1] (🐔)       chicken
        0x1F415, AGS.Extended_Pictographic, ; E0.7   [1] (🐕)       dog
        0x1F416, AGS.Extended_Pictographic, ; E1.0   [1] (🐖)       pig
        0x1F42A, AGS.Extended_Pictographic, ; E1.0   [1] (🐪)       camel
        0x1F43F, AGS.Extended_Pictographic, ; E0.7   [1] (🐿️)       chipmunk
        0x1F440, AGS.Extended_Pictographic, ; E0.6   [1] (👀)       eyes
        0x1F441, AGS.Extended_Pictographic, ; E0.7   [1] (👁️)       eye
        0x1F465, AGS.Extended_Pictographic, ; E1.0   [1] (👥)       busts in silhouette
        0x1F4AD, AGS.Extended_Pictographic, ; E1.0   [1] (💭)       thought balloon
        0x1F4EE, AGS.Extended_Pictographic, ; E0.6   [1] (📮)       postbox
        0x1F4EF, AGS.Extended_Pictographic, ; E1.0   [1] (📯)       postal horn
        0x1F4F5, AGS.Extended_Pictographic, ; E1.0   [1] (📵)       no mobile phones
        0x1F4F8, AGS.Extended_Pictographic, ; E1.0   [1] (📸)       camera with flash
        0x1F4FD, AGS.Extended_Pictographic, ; E0.7   [1] (📽️)       film projector
        0x1F503, AGS.Extended_Pictographic, ; E0.6   [1] (🔃)       clockwise vertical arrows
        0x1F508, AGS.Extended_Pictographic, ; E0.7   [1] (🔈)       speaker low volume
        0x1F509, AGS.Extended_Pictographic, ; E1.0   [1] (🔉)       speaker medium volume
        0x1F515, AGS.Extended_Pictographic, ; E1.0   [1] (🔕)       bell with slash
        0x1F57A, AGS.Extended_Pictographic, ; E3.0   [1] (🕺)       man dancing
        0x1F587, AGS.Extended_Pictographic, ; E0.7   [1] (🖇️)       linked paperclips
        0x1F590, AGS.Extended_Pictographic, ; E0.7   [1] (🖐️)       hand with fingers splayed
        0x1F5A4, AGS.Extended_Pictographic, ; E3.0   [1] (🖤)       black heart
        0x1F5A5, AGS.Extended_Pictographic, ; E0.7   [1] (🖥️)       desktop computer
        0x1F5A8, AGS.Extended_Pictographic, ; E0.7   [1] (🖨️)       printer
        0x1F5BC, AGS.Extended_Pictographic, ; E0.7   [1] (🖼️)       framed picture
        0x1F5E1, AGS.Extended_Pictographic, ; E0.7   [1] (🗡️)       dagger
        0x1F5E3, AGS.Extended_Pictographic, ; E0.7   [1] (🗣️)       speaking head
        0x1F5E8, AGS.Extended_Pictographic, ; E2.0   [1] (🗨️)       left speech bubble
        0x1F5EF, AGS.Extended_Pictographic, ; E0.7   [1] (🗯️)       right anger bubble
        0x1F5F3, AGS.Extended_Pictographic, ; E0.7   [1] (🗳️)       ballot box with ballot
        0x1F5FA, AGS.Extended_Pictographic, ; E0.7   [1] (🗺️)       world map
        0x1F600, AGS.Extended_Pictographic, ; E1.0   [1] (😀)       grinning face
        0x1F60E, AGS.Extended_Pictographic, ; E1.0   [1] (😎)       smiling face with sunglasses
        0x1F60F, AGS.Extended_Pictographic, ; E0.6   [1] (😏)       smirking face
        0x1F610, AGS.Extended_Pictographic, ; E0.7   [1] (😐)       neutral face
        0x1F611, AGS.Extended_Pictographic, ; E1.0   [1] (😑)       expressionless face
        0x1F615, AGS.Extended_Pictographic, ; E1.0   [1] (😕)       confused face
        0x1F616, AGS.Extended_Pictographic, ; E0.6   [1] (😖)       confounded face
        0x1F617, AGS.Extended_Pictographic, ; E1.0   [1] (😗)       kissing face
        0x1F618, AGS.Extended_Pictographic, ; E0.6   [1] (😘)       face blowing a kiss
        0x1F619, AGS.Extended_Pictographic, ; E1.0   [1] (😙)       kissing face with smiling eyes
        0x1F61A, AGS.Extended_Pictographic, ; E0.6   [1] (😚)       kissing face with closed eyes
        0x1F61B, AGS.Extended_Pictographic, ; E1.0   [1] (😛)       face with tongue
        0x1F61F, AGS.Extended_Pictographic, ; E1.0   [1] (😟)       worried face
        0x1F62C, AGS.Extended_Pictographic, ; E1.0   [1] (😬)       grimacing face
        0x1F62D, AGS.Extended_Pictographic, ; E0.6   [1] (😭)       loudly crying face
        0x1F634, AGS.Extended_Pictographic, ; E1.0   [1] (😴)       sleeping face
        0x1F635, AGS.Extended_Pictographic, ; E0.6   [1] (😵)       face with crossed-out eyes
        0x1F636, AGS.Extended_Pictographic, ; E1.0   [1] (😶)       face without mouth
        0x1F680, AGS.Extended_Pictographic, ; E0.6   [1] (🚀)       rocket
        0x1F686, AGS.Extended_Pictographic, ; E1.0   [1] (🚆)       train
        0x1F687, AGS.Extended_Pictographic, ; E0.6   [1] (🚇)       metro
        0x1F688, AGS.Extended_Pictographic, ; E1.0   [1] (🚈)       light rail
        0x1F689, AGS.Extended_Pictographic, ; E0.6   [1] (🚉)       station
        0x1F68C, AGS.Extended_Pictographic, ; E0.6   [1] (🚌)       bus
        0x1F68D, AGS.Extended_Pictographic, ; E0.7   [1] (🚍)       oncoming bus
        0x1F68E, AGS.Extended_Pictographic, ; E1.0   [1] (🚎)       trolleybus
        0x1F68F, AGS.Extended_Pictographic, ; E0.6   [1] (🚏)       bus stop
        0x1F690, AGS.Extended_Pictographic, ; E1.0   [1] (🚐)       minibus
        0x1F694, AGS.Extended_Pictographic, ; E0.7   [1] (🚔)       oncoming police car
        0x1F695, AGS.Extended_Pictographic, ; E0.6   [1] (🚕)       taxi
        0x1F696, AGS.Extended_Pictographic, ; E1.0   [1] (🚖)       oncoming taxi
        0x1F697, AGS.Extended_Pictographic, ; E0.6   [1] (🚗)       automobile
        0x1F698, AGS.Extended_Pictographic, ; E0.7   [1] (🚘)       oncoming automobile
        0x1F6A2, AGS.Extended_Pictographic, ; E0.6   [1] (🚢)       ship
        0x1F6A3, AGS.Extended_Pictographic, ; E1.0   [1] (🚣)       person rowing boat
        0x1F6A6, AGS.Extended_Pictographic, ; E1.0   [1] (🚦)       vertical traffic light
        0x1F6B2, AGS.Extended_Pictographic, ; E0.6   [1] (🚲)       bicycle
        0x1F6B6, AGS.Extended_Pictographic, ; E0.6   [1] (🚶)       person walking
        0x1F6BF, AGS.Extended_Pictographic, ; E1.0   [1] (🚿)       shower
        0x1F6C0, AGS.Extended_Pictographic, ; E0.6   [1] (🛀)       person taking bath
        0x1F6CB, AGS.Extended_Pictographic, ; E0.7   [1] (🛋️)       couch and lamp
        0x1F6CC, AGS.Extended_Pictographic, ; E1.0   [1] (🛌)       person in bed
        0x1F6D0, AGS.Extended_Pictographic, ; E1.0   [1] (🛐)       place of worship
        0x1F6D5, AGS.Extended_Pictographic, ; E12.0  [1] (🛕)       hindu temple
        0x1F6D8, AGS.Extended_Pictographic, ; E17.0  [1] (🛘)       landslide
        0x1F6DC, AGS.Extended_Pictographic, ; E15.0  [1] (🛜)       wireless
        0x1F6E9, AGS.Extended_Pictographic, ; E0.7   [1] (🛩️)       small airplane
        0x1F6F0, AGS.Extended_Pictographic, ; E0.7   [1] (🛰️)       satellite
        0x1F6F3, AGS.Extended_Pictographic, ; E0.7   [1] (🛳️)       passenger ship
        0x1F6F9, AGS.Extended_Pictographic, ; E11.0  [1] (🛹)       skateboard
        0x1F6FA, AGS.Extended_Pictographic, ; E12.0  [1] (🛺)       auto rickshaw
        0x1F7F0, AGS.Extended_Pictographic, ; E14.0  [1] (🟰)       heavy equals sign
        0x1F90C, AGS.Extended_Pictographic, ; E13.0  [1] (🤌)       pinched fingers
        0x1F91F, AGS.Extended_Pictographic, ; E5.0   [1] (🤟)       love-you gesture
        0x1F930, AGS.Extended_Pictographic, ; E3.0   [1] (🤰)       pregnant woman
        0x1F93F, AGS.Extended_Pictographic, ; E12.0  [1] (🤿)       diving mask
        0x1F94C, AGS.Extended_Pictographic, ; E5.0   [1] (🥌)       curling stone
        0x1F971, AGS.Extended_Pictographic, ; E12.0  [1] (🥱)       yawning face
        0x1F972, AGS.Extended_Pictographic, ; E13.0  [1] (🥲)       smiling face with tear
        0x1F979, AGS.Extended_Pictographic, ; E14.0  [1] (🥹)       face holding back tears
        0x1F97A, AGS.Extended_Pictographic, ; E11.0  [1] (🥺)       pleading face
        0x1F97B, AGS.Extended_Pictographic, ; E12.0  [1] (🥻)       sari
        0x1F9C0, AGS.Extended_Pictographic, ; E1.0   [1] (🧀)       cheese wedge
        0x1F9CB, AGS.Extended_Pictographic, ; E13.0  [1] (🧋)       bubble tea
        0x1F9CC, AGS.Extended_Pictographic, ; E14.0  [1] (🧌)       troll
        0x1FA74, AGS.Extended_Pictographic, ; E13.0  [1] (🩴)       thong sandal
        0x1FA89, AGS.Extended_Pictographic, ; E16.0  [1] (🪉)       harp
        0x1FA8A, AGS.Extended_Pictographic, ; E17.0  [1] (🪊)       trombone
        0x1FA8E, AGS.Extended_Pictographic, ; E17.0  [1] (🪎)       treasure chest
        0x1FA8F, AGS.Extended_Pictographic, ; E16.0  [1] (🪏)       shovel
        0x1FABE, AGS.Extended_Pictographic, ; E16.0  [1] (🪾)       leafless tree
        0x1FABF, AGS.Extended_Pictographic, ; E15.0  [1] (🪿)       goose
        0x1FAC6, AGS.Extended_Pictographic, ; E16.0  [1] (🫆)       fingerprint
        0x1FAC7, AGS.Extended_Pictographic, ; E0.0   [1] (🫇)       <reserved-1FAC7>
        0x1FAC8, AGS.Extended_Pictographic, ; E17.0  [1] (🫈)       hairy creature
        0x1FACD, AGS.Extended_Pictographic, ; E17.0  [1] (🫍)       orca
        0x1FADC, AGS.Extended_Pictographic, ; E16.0  [1] (🫜)       root vegetable
        0x1FADF, AGS.Extended_Pictographic, ; E16.0  [1] (🫟)       splatter
        0x1FAE8, AGS.Extended_Pictographic, ; E15.0  [1] (🫨)       shaking face
        0x1FAE9, AGS.Extended_Pictographic, ; E16.0  [1] (🫩)       face with bags under eyes
        0x1FAEA, AGS.Extended_Pictographic, ; E17.0  [1] (🫪)       distorted face
        0x1FAEF, AGS.Extended_Pictographic, ; E17.0  [1] (🫯)       fight cloud
    )
}
