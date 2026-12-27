# How Lisp is laid out

What the compiler, the kernel, the collector and the first world all have to agree on. The reasons are the measurements in `hardware.md` : code that stays in the cache is what is quick, so the common things have to be 16 bit instructions.

## Words

A Lisp value is 32 bits. The bottom bits say what it is.

| Bottom bits | What |
| --- | --- |
| `1` | A fixnum, of 31 bits : n is held as 2n + 1 |
| `000` | A cons, at that address : the car at 0, the cdr at 4 |
| `100` | Any other object. The header is 4 before the address, and its first slot is at 0 |
| `010` | A character, or a marker such as "unbound" : bits 3 to 7 say which, and 8 to 31 are the character |
| `110` | A header, which is only found at the start of an object : bits 3 to 7 are the type, and 8 to 31 the length |

- **Every pointer is a multiple of 4**, so a car, a cdr and the first 32 slots of an object are all reached by 16 bit loads. That is why the fixnums have the odd numbers.
- **Objects start at multiples of 8.** An object of an even number of slots has a word wasted after it.
- **`NIL` is a cons whose car and cdr are `NIL`**, so `car` and `cdr` have no special case. `consp` has to check for it, and so do the functions that look inside symbols.
- Memory can be read from one end to the other : a word that is a header starts an object, and anything else starts a cons.

## Types of object

| Type | Slots |
| --- | --- |
| Symbol | value, function, name, property list, package |
| Function | entry address, information, then its constants, or what a closure has closed over |
| Vector | its elements |
| String | characters of 8 bits. The length is in characters. Unicode is put off till later |
| Bytes | 8 bit numbers |
| Words | 32 bit numbers that the collector doesn't look at |
| Bignum | 32 bit digits, the least first, in two's complement |
| Float | one single float |
| Structure | its class, then its slots. Hash tables, packages, streams and CLOS objects are all structures |
| Array | anything with more than one dimension, a fill pointer, or that shares another's elements |
| Code | instructions |

## Registers

| Register | What |
| --- | --- |
| `a0` to `a3` | The first four arguments, and the first four values returned |
| `a4` to `a6` | Anything that isn't a Lisp value, for 16 bit instructions |
| `a7` | How many arguments, and on return how many values. It is not a Lisp value |
| `s0` | The function that is running, for its constants (it can be used by 16 bit loads) |
| `s1` | The thread. Everything of a thread's own is reached through this |
| `s2` | `NIL` |
| `s3`, `s4` | Where the next new object goes, and the end of that space |
| `s5` | The table of cards |
| `sp`, `ra` | The Lisp stack, and the return address |
| `t0` to `t6` | The same. In a call, `t0` is the function and `t2` the symbol that it was found from |

**The collector looks at `a0` to `a3`, `s0` and the stack**, so when it can run they must only hold Lisp values. A return address points into the code area, where nothing moves, so it is left alone.

## Calling

- The caller puts the arguments in `a0` to `a3`, and any more on the stack, and the count in `a7`.
- It loads the symbol from its constants into `t2`, the symbol's function into `t0`, and the entry address from that, and jumps with `jalr`.
- A symbol with no function has one that signals the error. It knows which from `t2`.
- The callee checks `a7`, makes its frame, saves `ra` and `s0`, and moves `t0` to `s0`.
- **A frame has a fixed size, and starts with every slot valid**, so the collector needs no maps of the stack.
- The value is returned in `a0`, with 1 in `a7`. More than four values go in the thread.
- A call in the last place is a jump.
- A closure's constants are in the function that it was made from, which its second slot points to.

## The kernel

Compiled code calls C by jumping to a small number (`RV_KERNEL_TOP`). On the PC that stops the processor, and `lispm` does it. On the board the address comes from a table in the thread, so both kinds of call are `lw` and `jalr`, and the code is the same. There it goes to a few instructions that save the registers and change to the kernel's own stack, which is the bottom of the Lisp task's : the chip stops a task whose `sp` is outside its stack.

## Memory

| | Where | Size |
| --- | --- | --- |
| New objects | Internal RAM | 128K |
| Old objects, two halves | PSRAM, `$49000000` | 7.5MB each |
| `NIL`, then code, which never moves | PSRAM, `$48C00000` | 4MB |
| Cards | Internal RAM | 1 byte for each 1K of old objects |

- **A new object** is made by adding to `s3` and comparing it with `s4`. When it won't fit, the kernel collects.
- **A short collection** copies what is still used out of internal RAM. It starts from the registers, the stacks and the marked cards.
- **Storing a pointer in an object marks its card.** The old objects fill a 16MB block, so two shifts make the card's number out of any address, and a new object's comes out as some card or other, which does no harm. A card remembers where the first object in it starts, so that it can be read by itself.
- **A full collection** copies one half of the old objects to the other, a list's conses next to each other.
- The world is always at the same addresses, on the PC and the board, so nothing is changed when it is loaded.

## Special variables and threads

The value of a special variable is in its symbol. Binding one saves the old value on the thread's binding stack. When threads change, the bindings of one are taken off and the other's put on.

One thread's stack, catches, bindings and registers are in the ordinary places. When another is to run, they are copied to PSRAM, only as much of the stack as is used, and the other's are put back at the same addresses. So compiled code knows nothing of it, and the stack takes internal RAM only once. The collector looks at the copies too.

Threads change only at safe points : when a function makes its frame, and when a loop goes back. Both compare `sp` with one word in the thread. It is normally the lowest that the stack may go, so this finds a full stack too, and is made huge to interrupt it. That is also how Scroll Lock and the mouse get in.

## Ways out

- Leaving a block from the function that it is in is a jump. From a function inside it, it is a throw to a new cons that nothing else is `eq` to.
- `catch` returns twice, as C's `setjmp` does : with 0 in `t1`, and with 1 when something was thrown to it.
- `unwind-protect` is a catch that catches everything, does the clean up, and throws it on.
- Up to four values are kept by a clean up.

## The first world

1. `source/bootstrap/lisp.py` is a small Lisp in Python, enough to run the compiler.
2. It runs the compiler (`source/lisp/compiler`) on all of `source/lisp`, which gives code and objects at their final addresses.
3. They are written out as the world.
4. That world compiles the same files. **The two results must be the same to the byte**, so nothing in the compiler may depend on the order of a hash table, or on an address.
