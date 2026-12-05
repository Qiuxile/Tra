// Command tra is the terminal translator entry point.
package main

import (
	"os"

	"github.com/Qiuxile/Tra/internal/cli"
)

func main() {
	os.Exit(cli.Run(os.Args))
}
