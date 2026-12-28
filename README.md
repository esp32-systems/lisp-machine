# Lisp machine

A new Lisp machine for the Olimex ESP32-P4-PC board, and the PC. It isn't an emulator of an old one : it is a Common Lisp, compiled to the board's own RISC-V, with a window system written in Lisp.

It has a listener, which compiles what you type, an editor, an inspector, files, the internet, sound and settings. A program can be changed while it runs, and the whole machine can be saved as it is.

| | |
| --- | --- |
| [Installing it](documents/install.md) | On the board, Linux or Windows |
| [Using it](documents/usage.md) | Building it, starting it, and its options |
| [Tutorial](documents/tutorial.md) | From the first thing typed to a program of your own |
| [The language](documents/language.md) | Every function, macro and variable |
| [Compatibility](documents/compatibility.md) | What is different from Common Lisp and other Lisps |
| [The API](documents/api.md) | Using the machine from a program, and adding to it |
| [Books](documents/books.md) | What to read |
| [How it works](documents/development/system.md) | For anybody who wants to change it |
| [Limits](documents/limits.md) | What it doesn't do |
| [To do](documents/todo.md) | |

`documents/components` describes the parts, and `documents/development` how it is worked on. The plan is [here](documents/development/plans.md).

By Paul Robson and claude.ai. The licence is MIT : see [LICENSE](LICENSE), and [NOTICE](NOTICE) for the parts by others.
