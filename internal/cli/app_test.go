package cli

import "testing"

// TestSplitArrowStrictArguments pins down the arrow syntax: the translation
// input is the first argument, the language follows the arrow, and anything
// else on the command line is ignored.
func TestSplitArrowStrictArguments(t *testing.T) {
	cases := []struct {
		name     string
		args     []string
		wantText string
		wantLang string
		wantOK   bool
	}{
		{"spaced", []string{"你好", "->", "en"}, "你好", "en", true},
		{"quoted content", []string{"hello world", "->", "zh"}, "hello world", "zh", true},
		{"extra args ignored", []string{"你好", "->", "en", "extra", "junk"}, "你好", "en", true},
		{"only first arg is content", []string{"hello", "world", "->", "en"}, "hello", "en", true},
		{"glued in first arg", []string{"你好->en"}, "你好", "en", true},
		{"glued with extra args", []string{"你好->en", "junk"}, "你好", "en", true},
		{"unicode arrow glued", []string{"你好→ja"}, "你好", "ja", true},
		{"prefix arrow for stdin", []string{"->", "en"}, "", "en", true},
		{"prefix arrow glued", []string{"->en"}, "", "en", true},
		{"alias language", []string{"hello", "->", "中文"}, "hello", "zh", true},
		{"no arrow joins all args", []string{"hello", "world"}, "hello world", "", false},
		{"plain text keeps arrows", []string{"a->b", "hello"}, "a->b hello", "", false},
		{"unusable arrow falls back", []string{"hello", "->", "world"}, "hello -> world", "", false},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			text, code, ok := splitArrow("en", tc.args)
			if ok != tc.wantOK {
				t.Fatalf("ok = %v, want %v (text=%q code=%q)", ok, tc.wantOK, text, code)
			}
			if text != tc.wantText {
				t.Fatalf("text = %q, want %q", text, tc.wantText)
			}
			if code != tc.wantLang {
				t.Fatalf("lang = %q, want %q", code, tc.wantLang)
			}
		})
	}
}
