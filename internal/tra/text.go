package tra

import "regexp"

// ansiRe matches colour/OSC escape sequences produced by command output and
// by some model responses.
var ansiRe = regexp.MustCompile(`\x1b\[[0-9;?]*[a-zA-Z]|\x1b\][^\x07]*\x07|\x1b[=>]`)

// StripANSI removes terminal escape sequences so raw output cannot corrupt the
// rendered view or the translated text.
func StripANSI(s string) string {
	return ansiRe.ReplaceAllString(s, "")
}
