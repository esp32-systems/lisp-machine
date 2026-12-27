# Books and tutorials

What to read, and how well it goes with this machine (December 2026). [Compatibility](compatibility.md) has the details. The links were checked on 27th December 2026.

## Start here

| | |
| --- | --- |
| [Our tutorial](tutorial.md) | An hour, and all of it works here |
| **[Common Lisp : A Gentle Introduction to Symbolic Computation](https://www.cs.cmu.edu/~dst/LispBook/)**, David Touretzky | **The one to begin with**, and free from the author. It is for people who have never programmed, is slow and clear, and has exercises. Nearly all of it is lists, functions and recursion, which is what this machine has. Its drawing tools (`sdraw`, `dtrace`) need loading separately, and may not work |
| **[Practical Common Lisp](https://gigamonkeys.com/book/)**, Peter Seibel | **The one to begin with if you can program already.** Free to read. Chapters 2 to 13 are the best match, except for the file handling in chapter 3. Chapters 14 and 16 onwards need streams, CLOS or packages, which aren't here yet |

## Next

| | |
| --- | --- |
| **ANSI Common Lisp**, Paul Graham | Short and dense, with good exercises, and a summary of the whole language at the back. Its early chapters suit this machine well |
| **[On Lisp](https://paulgraham.com/onlisp.html)**, Paul Graham | All about macros, and free. The best book on what is special about Lisp. It hardly uses CLOS until its last chapter |
| **[Paradigms of Artificial Intelligence Programming](https://github.com/norvig/paip-lisp)**, Peter Norvig | Free. Real programs, beautifully explained : ELIZA, a problem solver, Prolog, a Lisp compiler. They are mostly lists and functions, so much of it should come across with small changes |
| **[Land of Lisp](http://landoflisp.com/)**, Conrad Barski | Written as comics, with a game in every chapter. The early games are text, and suit this machine |
| **[Let Over Lambda](https://letoverlambda.com/)**, Doug Hoyte | Macros again, for when *On Lisp* seems easy |

## To look things up in

| | |
| --- | --- |
| [Everything in this machine's language](language.md) | What is really here |
| [The Common Lisp HyperSpec](https://www.lispworks.com/documentation/HyperSpec/Front/) | The standard. Exact, and not for learning from. If something here does otherwise, and `compatibility.md` doesn't say so, it is a mistake of ours |
| [Common Lisp the Language, 2nd edition](https://www.cs.cmu.edu/Groups/AI/html/cltl/cltl2.html), Guy Steele | Older than the standard, and easier to read |
| [The Common Lisp Cookbook](https://lispcookbook.github.io/cl-cookbook/) | How to do everyday things. Much of it uses libraries, which won't load here |

## The old Lisp machines

For where the idea comes from. None of their software runs here.

| | |
| --- | --- |
| [Symbolics' manuals](https://bitsavers.org/pdf/symbolics/) at Bitsavers | |
| [Interlisp](https://interlisp.org/), brought back to life | Xerox's, which runs on a PC today |
| **Lisp in Small Pieces**, Christian Queinnec | How Lisps and their compilers are made. For anybody who wants to work on this one |
