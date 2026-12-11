# andor3-ioc-rs

areaDetector driver and IOC for Andor sCMOS cameras (Zyla, Neo, iStar)
through the Andor SDK3, called directly through hand-declared bindings to
`atcore`. A Rust port of
[ADAndor3](https://github.com/areaDetector/ADAndor3) master 8d250fd
(`andor3App/src/andor3.cpp`), built on
[epics-rs](https://github.com/epics-rs/epics-rs) 0.37.0.

- `ad-andor3/`: the driver crate.
- `andor3-ioc/`: the IOC binary (CA + PVA), its `st.cmd`, records and
  autosave request files.

**Platform:** Linux only. The build script looks for the SDK's Linux
layout, `lib/libatcore.so` under `ANDOR_SDK3_ROOT`; the Windows SDK's
layout is not supported.

## Andor SDK3

The SDK is Andor's download and is not part of this repository. Its
installer, `install_andor`, puts `lib/` and `include/` under `/usr/local`.
The build finds `libatcore.so` under `ANDOR_SDK3_ROOT` (default
`/usr/local`):

```sh
export ANDOR_SDK3_ROOT=/usr/local
```

The build script links `$ANDOR_SDK3_ROOT/lib/libatcore.so` and writes that
directory into the IOC's and the tests' DT_RPATH, so they run without
`LD_LIBRARY_PATH`. It is DT_RPATH, not RUNPATH: `libatcore` loads the
camera libraries beside it with `dlopen`, which only the executable's
DT_RPATH covers.

Without the SDK the build script warns and emits no link flags, so
`cargo check` and `cargo clippy` still pass, but the test and IOC binaries
fail at link.

## Build

```sh
cargo build --release
```

## Run

```sh
cargo run -p andor3-ioc --release -- andor3-ioc/st.cmd
```

Andor's installer always installs `libatdevsimcam`, whose two simulated
cameras (`SIMCAM CMOS`, serials `SFT-1000` and `SFT-1001`) the SDK lists
after any real one. `CAMERA` in `st.cmd` defaults to `auto`, which opens
the only camera attached that is not a simulator. A camera another port
of this IOC holds is passed over, so once one port has opened a camera by
its serial, a second port's `auto` opens the remaining one. With none,
with more than one, or with a device it cannot identify (one that does
not open, held by another process, or whose serial number does not read
or is empty, or whose model does not read), `andor3Config` fails and
names every device it saw. Set `CAMERA` to a serial number then, in
`st.cmd` or in the environment, or to pin the IOC to one camera. An index
also selects a camera, but with no camera attached an index can select a
simulator. `CAMERA=SFT-1000` runs the IOC on the first simulator, which
the tests also open:

```sh
CAMERA=SFT-1000 cargo run -p andor3-ioc -- andor3-ioc/st.cmd
```

- **iocsh:** `andor3Config(portName, cameraSerial, maxBuffers, maxMemory,
  priority, stackSize, maxFrames)`, where `cameraSerial` is a serial
  number, a zero-based camera index or `auto` (not in C: the only camera
  that is not a simulator) and `maxFrames` is the number of SDK frame
  buffers (0 for 10). An empty `portName` or `cameraSerial` is refused as
  a missing one. `maxBuffers`, `priority` and `stackSize` are accepted and
  unused.
- **Records:** `andor3-ioc/db/andor3.template` and
  `andor3-ioc/db/andor3_settings.req` are upstream's, unchanged. The
  plugins, `commonPlugins.cmd` and ADCore's records come from the
  `ad-core-rs` and `ad-plugins-rs` crates.

## Behaviour that differs from C

- **No camera, no IOC:** the IOC runs only with its camera, so its absence
  shows as the PVs disconnecting. During boot `andor3Config` exits the IOC
  with status 1 when it fails: an argument missing, the port name taken,
  the camera not opening. After `iocInit` (at the prompt or in a script)
  it prints the error and returns instead, leaving the IOC and its other
  ports running and no camera, library hold or port name held. The camera
  is gone when `CameraPresent` reports it so, or when any SDK call the
  driver makes, a parameter write on an idle IOC as much as a frame wait,
  fails with `AT_ERR_CONNECTION`, or with `AT_ERR_COMM` while
  `CameraPresent` then reads false or fails with `AT_ERR_CONNECTION`. That
  ends the acquisition, sets DetectorState Error with the reason, and exits
  the IOC with status 1 through `epicsExit`, so the driver's tasks are
  joined and the camera closed first. In an exit already under way
  (`exit`, SIGTERM), a loss met once andor3's exit callback has run closes
  the camera and starts no second exit; one met earlier in the exit, while
  `iocShutdown` and the plugin ports' callbacks run, can still end the IOC
  with status 1.
- **Overflow stops the run:** a frame wait that fails for any reason but
  a lost camera, `AT_ERR_HARDWARE_OVERFLOW` among them, ends the
  acquisition: the camera is stopped and flushed, Acquire goes to 0,
  DetectorState to Error, and StatusMessage gives the reason. A run left
  with no frame buffer queued fails the same way. C logs the error and
  waits again, but after an overflow no buffer comes back, so its
  acquisition stalls with no error shown.
- **NumImages applies to the next run:** a Fixed run's start sets the
  camera's FrameCount to NumImages × AccumulateCount, so a NumImages
  written during a run takes effect at the next one. C writes FrameCount
  on every NumImages write, which the SDK refuses in Continuous mode, and a
  Fixed run after that waits for frames the camera never sends.

## Tests

```sh
cargo nextest run --workspace --run-ignored all
```

The tests run the driver and the IOC against the SDK's simulated camera
(`SIMCAM CMOS`, serials `SFT-1000` and `SFT-1001`), so they need the SDK
like the IOC binary does.

## License

The Rust code is under [LICENSE](LICENSE); the driver is a port of
ADAndor3, whose notice is in [LICENSE-ADAndor3](LICENSE-ADAndor3).
