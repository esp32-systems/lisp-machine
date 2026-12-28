# What it doesn't do

- **The Windows version can't fetch pages** (`fetch`, `fetch-file`), as it is built without libcurl. The board and Linux can.
- The board's sound is mono, as its chip is. The PC's is stereo.
- I2C, SPI and separate pins are only on the board, and have only been tried with nothing connected.
- The display is always 24 bit : the board's hardware can't show anything else.
- The plain text screen's font has an arrow where `~` should be.
