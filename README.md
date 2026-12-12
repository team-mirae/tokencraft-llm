# tokencraft-llm

A small typed language model written entirely in [tokencraft](https://github.com/team-mirae/tokencraft), from Mirae Research. It takes any text as input and answers with one of a fixed set of outputs, with a probability for each. It exists to show that tokencraft can be used for real work: the model, its training and its maths are all tokencraft, compiled by tokencraft's own toolchain to a static binary with no libc.

> **What it is and is not.** It is a one-layer transformer with about 19,000 parameters, trained from scratch on 160 sentences in about two seconds. It is a working demonstration, not a large model: it knows only the words it was shown. The shape of the idea follows decision models such as TypeSafe's Jev, which answer a typed question with a choice among fixed options; this project is not affiliated with TypeSafe and shares no code or weights with it.

## Ask it

The model here answers one question: which desk should a customer's message go to? Its outputs are `billing`, `technical`, `account` and `shipping`.

```sh
# the toolchain: one file, from tokencraft's releases (Linux or macOS, amd64 or arm64)
os=$(uname -s | tr A-Z a-z | sed 's/darwin/macos/'); arch=$(uname -m | sed 's/x86_64/amd64/; s/aarch64/arm64/')
curl -fsSL https://github.com/team-mirae/tokencraft/releases/download/v0.1.0/tokencraft-$os-$arch.tar.gz | tar xz

echo "where is my parcel, the tracking has not moved" |
  ./tokencraft run bin/ask.tc src/*.tc task/support.tc model/weights.tc
```

```lisp
(answer shipping 0.8977)
(choice (billing 0.0334) (technical 0.0679) (account 0.0011) (shipping 0.8977))
```

`run` uses tokencraft's interpreter, which works on every host. On Linux, `build` makes a native binary of 177 KB, of which 150 KB are the weights:

```sh
./tokencraft build --target amd64 -o ask bin/ask.tc src/*.tc task/support.tc model/weights.tc
echo "I forgot my password" | ./ask
```

The answer is always one of the fixed outputs, whatever the input: empty text, binary bytes and text in another language all get an answer. Code that calls it reads typed data, not prose.

## How well it does

`fit` reports one line, which is also the first comment of `model/weights.tc`:

```lisp
(fit (examples 160) (epochs 20) (temperature 8.2500) (learned (right 160) (of 160) (loss 0.1832)) (aside (right 21) (of 32) (loss 0.7713)) (heldout (right 43) (of 48) (loss 0.5200)))
```

| Examples | What they are | Right |
| --- | --- | --- |
| learned | 160 sentences the model trained on | 160 of 160 |
| aside | 32 training sentences kept out of learning, used only to calibrate | 21 of 32 |
| heldout | 48 sentences written separately and never used in training | 43 of 48 |

Read these as a rough guide. The sets are small, and the number of training passes was settled after looking at the held-out loss for a few values, so the held-out figure is somewhat flattering.

**Calibration.** A model that has learned its examples by heart is far too sure of itself. `fit` therefore keeps one example in six aside, and after training picks the temperature at which the model's probabilities best fit those unseen examples. That temperature, 8.25 here, is stored with the weights and applied by `ask`. It does not change which output is chosen, only how sure the model claims to be.

## Make a model of another question

Everything specific to the question is in one file, [`task/support.tc`](task/support.tc): the names of the outputs, the examples to learn from, and the held-out examples. To ask something else, write another file like it and train:

```sh
./tokencraft build --target amd64 -o fit bin/fit.tc src/*.tc task/yours.tc
./fit > model/weights.tc
```

`fit` writes the weights as a tokencraft module, which is then compiled into `ask` like any other source file. Training needs a native binary; the interpreter is too slow for it.

## What is in the repository

| Path | What it is |
| --- | --- |
| [`src/math.tc`](src/math.tc) | `exp` and `ln`, built from the float operations Core has |
| [`src/rng.tc`](src/rng.tc) | Random numbers that are the same on every machine (splitmix64) |
| [`src/tensor.tc`](src/tensor.tc) | Arithmetic on rows of `f64`: three matrix products, relu, softmax and their gradients |
| [`src/model.tc`](src/model.tc) | The transformer: forward pass, backward pass written out by hand, initialisation, the Adam step |
| [`src/text.tc`](src/text.tc) | Any bytes to tokens: words, hashed into a fixed vocabulary |
| [`src/data.tc`](src/data.tc), [`src/out.tc`](src/out.tc), [`src/config.tc`](src/config.tc) | Examples, text output, and the sizes and training settings |
| [`bin/fit.tc`](bin/fit.tc), [`bin/ask.tc`](bin/ask.tc) | The two programs |
| [`task/support.tc`](task/support.tc) | The question: outputs and examples |
| [`model/weights.tc`](model/weights.tc) | The trained parameters, written by `fit` |
| [`tests/`](tests/) | Examples that tokencraft runs as tests, and sample questions with their expected answers |

About 2,100 lines of tokencraft make up the library and the two programs. The heap, the growable byte buffer and the hash come from tokencraft's standard library.

## What it showed about tokencraft

- **Training is reproducible to the byte.** `fit` on an amd64 machine and on an arm64 machine writes the same `weights.tc`, and CI fails if either differs from the file checked in. Every float operation is defined by tokencraft, and `exp` and `ln` are written from those operations, so nothing depends on a maths library.
- **The backward pass is tested, not trusted.** [`tests/model.tc`](tests/model.tc) compares the gradient of every one of a small model's 164 parameters with a difference quotient of the forward pass.
- **The interpreter and the binaries agree.** `ask` gives the same answers under `tokencraft run` and as a native binary on both architectures.
- **The toolchain caught real mistakes while this was written.** A tail call that handed on a buffer in the frame it was giving up, and a three-number buffer read as four, were each reported with the path of the instruction and the calls that led to it.
- **The developer handles memory, and it was little work.** Every buffer the model needs is made once and used again, so asking allocates nothing per input. `tokencraft run --mem-report` shows one 64 KiB chunk taken in all and no place whose memory grows.

## Limits

- **It knows its training words.** A word it never saw is just another hashed token, and unrelated words can share a token.
- **There is no "none of these".** A greeting gets routed to a desk like anything else, sometimes confidently. A real use would add an output for it, with examples.
- **The probabilities are calibrated on 32 sentences.** They are far better than the raw ones and still rough.
- **It reads at most the first 16 words** of an input, and treats everything but ASCII letters and digits as a separator.

## Test

```sh
./test.sh ./tokencraft
```

It checks every module, runs the tests, and asks the sample questions in the interpreter. On Linux it also builds both programs, trains, compares the result with `model/weights.tc`, and asks again as a native binary. CI runs it on amd64 and arm64 with the released toolchain.

## License

[MIT](LICENSE), copyright 2026 Mirae Research (미래 리서치).
