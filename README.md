# andor3-ioc-rs

areaDetector driver and IOC for Andor sCMOS cameras (Zyla, Neo, iStar)
through the Andor SDK3, called directly through hand-declared bindings to
`atcore`. A Rust port of
[ADAndor3](https://github.com/areaDetector/ADAndor3) master 8d250fd
(`andor3App/src/andor3.cpp`), built on
[epics-rs](https://github.com/epics-rs/epics-rs) 0.38.0.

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

## BL7C deployment

`andor3-ioc/iocBoot/bl7c/` replaces BL7C's C Zyla IOC
(`iocBoot/iocAndor3`): the same PV prefix `BL7C:Zyla:`, the same procServ
name `Zyla` on console port 20099, and start scripts of the same names.

**Build on the BL7C host.** A release binary built on Ubuntu 24.04 needs
glibc 2.34 (`objdump -T`: `__libc_start_main` and the pthread calls at
`GLIBC_2.34`; its two `GLIBC_2.39` symbols are weak) and does not load on
an older one. The C IOC's binary was built with Ubuntu 20.04's GCC 9.3
(its `.comment`), whose glibc is 2.31; `ldd --version` on the host tells.
The binary also carries build-machine paths: `$(ADCORE)`, `$(AUTOSAVE)`
and `$(CALC)`, which st.cmd loads records and request files from, point
into the cargo registry it was built from, and its rpath into the SDK it
linked. Build it on the host, with the SDK where the C IOC finds it (its
`runProcServ_Zyla.sh` puts `/usr/local/lib` on `LD_LIBRARY_PATH`):

```sh
ANDOR_SDK3_ROOT=/usr/local cargo build --release -p andor3-ioc
```

This needs the toolchain `rust-toolchain.toml` names (rustup installs it)
and access to crates.io. The binary then needs `libatcore.so.3`, found
through its rpath, and the system's libc, libm and libgcc_s (libatcore
brings libstdc++, libpthread and libdl), so the scripts set no
`LD_LIBRARY_PATH`. `runProcServ_Zyla.sh` runs `target/release/andor3-ioc`
of this checkout (`IOC_BIN` at its top); every script takes the boot
directory from where it sits, and `start_zyla` points st.cmd's `$(TOP)`
at the checkout holding it rather than the one the binary was built in.

**Settings.** Stop the C IOC (`exit`, then `^Q`, at `telnet localhost
20099`) and copy its last autosave file here before the first start:

```sh
cp /usr/local/epics/synApps/support/areaDetector-R3-11/ADAndor3_Zyla/iocs/andor3IOC/iocBoot/iocAndor3/autosave/auto_settings_zyla.sav \
   andor3-ioc/iocBoot/bl7c/autosave/
```

The IOC restores from that file, so it boots with the C IOC's last
settings (exposure, AOI, plugin chain, file paths and names) instead of
the templates' defaults; copied after the C IOC stopped, the file holds
its final state. From then on the IOC saves there every 30 s and leaves
the C IOC's file as it was.

**File path.** TIFF1 and HDF1 restore a `FilePath` under `/SSD/db` (the C
file has `/SSD/db/2026/12/11/`). `/SSD/db` must exist and be writable by
the IOC's user; without it `FilePathExists_RBV` reads No and the plugins
cannot write there.

**Start, console, stop.**

```sh
cd andor3-ioc/iocBoot/bl7c
./manualStartZylaIOC       # MEDM's Andor3.adl, then runProcServ_Zyla.sh
./runProcServ_Zyla.sh      # the IOC alone
telnet localhost 20099     # the IOC console; Ctrl-] and quit leave it
./restartZylaIOC
```

`runProcServ_Zyla.sh` refuses while this IOC or the C IOC runs under the
same user (process `andor3-ioc` or `start_zyla`), waits up to 90 s for a
Zyla on USB (`lsusb`, 10 tries), and starts procServ with
`--noautorestart`, since the IOC exits when its camera is lost. At the
console `exit` stops the IOC and procServ stays: `^R` or `^X` starts the
IOC again, `^Q` quits procServ and frees the port. procServ waits the same
way after the IOC exits on its own. While procServ holds port 20099,
`runProcServ_Zyla.sh` fails with procServ's "Caught an exception creating
the initial control telnet port".

`restartZylaIOC` sends `exit` and Ctrl-C to the console, kills procServ
and runs `manualStartZylaIOC`, as C's does, with one deliberate
difference. C's kills with `-9` the PID in `pid.txt`, which its
`runProcServ_Zyla.sh` does not ask procServ to write (no `--pidfile`;
procServ writes one only when `PROCSERV_PID` is set in its environment),
so the PID can be left from an earlier run and name an unrelated process.
Here `runProcServ_Zyla.sh` has procServ write `pid.txt` into the boot
directory, and `restartZylaIOC` kills that PID only while it is still a
procServ running this directory's `start_zyla`.

**Back to the C IOC.** Stop this IOC (`exit`, then `^Q`, at its console)
and run the C IOC's `runProcServ_Zyla.sh` or `manualStartZylaIOC`; their
running-IOC check looks for `start_zyla` only and does not see this one.
Settings changed here stay in `andor3-ioc/iocBoot/bl7c/autosave/`.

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
