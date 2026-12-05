//go:build !windows

package tui

import (
	"context"
	"os"
	"os/exec"
	"syscall"
	"time"
)

// newShellCommand builds the Unix shell invocation.
//
// The user's login shell is preferred so PATH customisations and shell
// functions behave the way an interactive terminal would. The command runs in
// its own process group: cancelling a command kills the whole tree instead of
// leaving grandchildren behind when the shell exits.
func newShellCommand(ctx context.Context, line string) *exec.Cmd {
	shell, err := exec.LookPath(os.Getenv("SHELL"))
	if err != nil {
		// $SHELL may be unset or stale (common in containers); fall back to
		// the POSIX shell so the command still runs.
		shell = "sh"
	}

	cmd := exec.CommandContext(ctx, shell, "-c", line)
	cmd.SysProcAttr = &syscall.SysProcAttr{Setpgid: true}
	cmd.Cancel = func() error {
		if cmd.Process == nil {
			return nil
		}
		// A negative pid targets the process group created by Setpgid.
		if err := syscall.Kill(-cmd.Process.Pid, syscall.SIGKILL); err != nil {
			return cmd.Process.Kill()
		}
		return nil
	}
	// Do not let a stray child that inherited the output pipes keep Run
	// blocked after the command itself has exited.
	cmd.WaitDelay = 2 * time.Second
	return cmd
}
