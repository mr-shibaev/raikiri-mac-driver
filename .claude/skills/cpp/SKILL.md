---
name: cpp
description: How the C++ in raikiri-mac-driver is written - modern C++20 inside a DriverKit driver extension. Read before writing or changing anything in Driver/ or Tests/*.cpp, or App/*.c.
---

# C++ in this project

C++20, built by Xcode's clang for DriverKit. Warnings are errors, the Clang static analyzer
runs on every build, and `make lint` adds clang-format and clang-tidy (`bugprone-*`, `misc-*`,
`modernize-*`, `performance-*`, `readability-*`, all as errors). Read the `project` skill for
the checks to run.

## Two kinds of code

**Pure code, `Driver/RaikiriReport.h`.** Everything that turns bytes into other bytes. It
includes only the standard library, so it compiles for the driver and for a plain test
program alike.

- Every function is `[[nodiscard]] constexpr ... noexcept`.
- Input is `std::span<const std::uint8_t>`, never a pointer with a length. The function checks
  the size and the header bytes itself.
- "Not a report of this kind" is `std::nullopt` from a `std::optional`, not an error code and
  not an out-parameter.
- Fixed-size reports are `std::array`, with a `using` name for each (`XboxReport`,
  `XInputRumble`). Sizes and IDs are `inline constexpr` constants.
- Small repeated steps are local lambdas inside the function (`put16`, `s16`, `bit`), not
  file-level helpers.
- Aggregates are filled with designated initializers.
- Each report layout is written out in a comment above its constants, byte by byte. A changed
  layout changes that comment.

**Driver code, `Driver/RaikiriGamepad.cpp` and `.iig`.** Only what needs the OS: pipes,
buffers, the timer, the object's lifecycle. It calls the pure functions and does no bit
arithmetic of its own.

## Tests

`Tests/report_test.cpp` checks the pure code with `static_assert`, so a wrong mapping fails to
compile and the compiler prints the failed condition. A new mapping or a changed one gets its
`static_assert` in the same change. `make test` builds it with
`clang++ -std=c++20 -Wall -Wextra -Werror`.

To be testable this way a function must stay `constexpr`: no `reinterpret_cast`, no I/O, no
OS types inside `RaikiriReport.h`.

## DriverKit rules the code follows

- **No exceptions, no RTTI, no heap containers.** Errors are `kern_return_t`. OS objects are
  cast with `OSDynamicCast`. There is no `std::vector`, `std::string`, `std::function` or
  iostream in the driver; buffers are `std::array` or `IOBufferMemoryDescriptor`.
- **Allocation can fail.** The instance variables are one struct, `RaikiriGamepad_IVars`,
  created in `init` with `new (std::nothrow)` and checked, deleted in `free`.
- **Ownership is `OSSharedPtr`.** A DriverKit call that returns an object through an
  out-parameter gets `ptr.attach()`. No manual `retain` or `release`. A `Create...` or `Copy...`
  result is never held in a raw pointer.
- **Every status is checked where it is returned**, with an if-initializer:

  ```cpp
  if (const auto ret = ivars->interface->Open(this, 0, nullptr); ret != kIOReturnSuccess) {
      LOG("Open failed 0x%x", ret);
      return false;
  }
  ```

- **The `.iig` file is the interface.** A method that runs only inside the driver is marked
  `LOCALONLY`. A completion or timer callback is declared with `TYPE(...)` of the signature it
  implements and defined with `IMPL(RaikiriGamepad, Name)`; its action is created with the
  generated `CreateAction<Name>`. Parameters that `IMPL` names but the body does not use are
  voided with `(void)name;`.
- **Callbacks arrive on the driver's default dispatch queue**, one at a time. The state in
  `ivars` relies on that and has no locks. Anything that adds another queue must rethink this.
- **Asynchronous I/O keeps one transfer in flight.** A read is re-armed from its completion. A
  write while another is on its way is parked in `pendingRumble`, and a newer one replaces a
  parked one. Failures are counted, and after `kMaxFailures` in a row the path stops instead of
  retrying forever.
- **`Stop` flips `ivars->stopping`** and every callback returns early when it is set.
- **Logging** goes through the `LOG` macro, which prefixes `Raikiri: ` so
  `log show --predicate 'eventMessage CONTAINS "Raikiri: "'` finds it. Strings need
  `%{public}s`. Anything logged per report is capped by a counter: reports come a thousand
  times a second.

## Style

- File-local constants and helpers live in an anonymous namespace; shared ones in
  `namespace raikiri`.
- `constexpr` for every constant, with a comment saying where the number comes from when it
  is not obvious (an endpoint address, a packet size, a margin in milliseconds).
- `const auto` for locals, `auto *` for pointers, `nullptr`, `static_cast`. `reinterpret_cast`
  only at the edge where DriverKit hands out an address as an integer.
- Ranges algorithms over index loops: `std::ranges::copy`, `std::ranges::copy_n`.
- Byte tables are built with `std::to_array<uint8_t>({...})`.
- Formatting is clang-format's (`.clang-format`: LLVM base, 4 spaces, 120 columns, WebKit
  braces). Run `make format`, do not format by hand.
- A `NOLINT` names its check and its reason on the same line. There is one in the repository;
  a second one needs a reason as good.
- A check is switched off for the whole project only in `.clang-tidy`, with the reason in the
  comment at the top, as the present ones are.
- No helper function for logic used once: extend the function or the lambda that is there.
- Comments say why, and what the hardware does. A shortcut with a known ceiling gets a
  `ponytail:` comment naming the ceiling and the way up.

## C in the app

`App/USBReenumerate.c` is plain C against IOKit. It is in C because the IOKit USB plug-in
interface is a table of C function pointers reached through UUID macros that Swift does not
import. Its header is the app's bridging header. It is linted by the same clang-format and
clang-tidy.
