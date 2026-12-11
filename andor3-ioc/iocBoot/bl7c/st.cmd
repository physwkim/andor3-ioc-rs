#============================================================
# st.cmd — BL7C Zyla. Serves the PVs of the C IOC's
# iocBoot/iocAndor3/st.cmd.Zyla (ADCore R3-11).
#
# Usage:
#   cargo run -p andor3-ioc --release -- andor3-ioc/iocBoot/bl7c/st.cmd
# Copy the C IOC's autosave/auto_settings_zyla.sav into autosave/ here
# first; CAMERA=SFT-1000 runs it on the SDK's camera simulator.
#============================================================

epicsEnvSet("TOP", "$(ADANDOR3)")
epicsEnvSet("IOC", "bl7c")

epicsEnvSet("PREFIX", "BL7C:Zyla:")
epicsEnvSet("PORT",   "ANDOR2")
# C opens index 0; auto opens the one attached camera that is not a simulator.
epicsEnvSet("CAMERA", "$(CAMERA=auto)")
epicsEnvSet("QSIZE",  "21")
epicsEnvSet("XSIZE",  "2048")
epicsEnvSet("YSIZE",  "2048")
epicsEnvSet("NCHANS", "2048")
epicsEnvSet("CBUFFS", "500")

epicsEnvSet("EPICS_CA_MAX_ARRAY_BYTES", "100000000")
epicsEnvSet("EPICS_DB_INCLUDE_PATH", "$(ADCORE)/db")

# andor3Config(const char *portName, const char *cameraSerial, int maxBuffers,
#              size_t maxMemory, int priority, int stackSize,
#              int maxFrames)
andor3Config("$(PORT)", "$(CAMERA)", 0, 0, 0, 0, 10)

dbLoadRecords("$(ADCORE)/db/ADBase.template","P=$(PREFIX),R=cam1:,PORT=$(PORT),ADDR=0,TIMEOUT=1")
dbLoadRecords("$(ADCORE)/db/NDFile.template","P=$(PREFIX),R=cam1:,PORT=$(PORT),ADDR=0,TIMEOUT=1")
# Upstream ADAndor3 ec39669's andor3.template, as C loads it: no iStar
# gate and MCP records, PreAmpGain rather than the site's GainMode, and
# PreAmpGain not processed at init.
dbLoadRecords("$(TOP)/iocBoot/$(IOC)/andor3_ORG.template",   "P=$(PREFIX),R=cam1:,PORT=$(PORT),ADDR=0,TIMEOUT=1")

# Create a standard arrays plugin
NDStdArraysConfigure("Image1", 5, 0, "$(PORT)", 0, 0)
dbLoadRecords("$(ADCORE)/db/NDPluginBase.template","P=$(PREFIX),R=image1:,PORT=Image1,ADDR=0,TIMEOUT=1,NDARRAY_PORT=$(PORT),NDARRAY_ADDR=0")
dbLoadRecords("$(ADCORE)/db/NDStdArrays.template", "P=$(PREFIX),R=image1:,PORT=Image1,NDARRAY_PORT=$(PORT),ADDR=0,TIMEOUT=1,TYPE=Int16,FTVL=USHORT,NELEMENTS=10000000")

# Load all other plugins using commonPlugins.cmd
< $(TOP)/iocBoot/$(IOC)/commonPlugins.cmd

cd "$(TOP)/iocBoot/$(IOC)"

< save_restore_zyla.cmd

iocInit()

create_monitor_set("auto_settings_zyla.req", 30,"P=$(PREFIX), D=cam1:")
