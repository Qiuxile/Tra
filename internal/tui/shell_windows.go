//go:build windows

package tui

import (
	"context"
	"os/exec"
	"strconv"
	"syscall"
	"time"
)

// newShellCommand builds the Windows shell invocation.
//
// The console code page is switched to UTF-8 first, otherwise built-in
// commands print in the OEM code page and the output would be unreadable.
// Cancellation uses taskkill /T so child processes (for example a build
// started from the shell) are stopped together with the shell.
func newShellCommand(ctx context.Context, line string) *exec.Cmd {
	cmd := exec.CommandContext(ctx, "cmd", "/c", "chcp 65001>nul 2>&1 && "+line)
	cmd.SysProcAttr = &syscall.SysProcAttr{CreationFlags: syscall.CREATE_NEW_PROCESS_GROUP}
	cmd.Cancel = func() error {
		if cmd.Process == nil {
			return nil
		}
		kill := exec.Command("taskkill", "/T", "/F", "/PID", strconv.Itoa(cmd.Process.Pid))
		if err := kill.Run(); err != nil {
			return cmd.Process.Kill()
		}
		return nil
	}
	cmd.WaitDelay = 2 * time.Second
	return cmd
}
