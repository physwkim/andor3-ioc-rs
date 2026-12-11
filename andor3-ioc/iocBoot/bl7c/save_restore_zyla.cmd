# Autosave/restore
save_restoreSet_Debug(0)
save_restoreSet_IncompleteSetsOk(1)
save_restoreSet_DatedBackupFiles(0)
save_restoreSet_NumSeqFiles(3)
#save_restoreSet_SeqPeriodInSeconds(300)
#
set_savefile_path("$(TOP)/iocBoot/$(IOC)", "autosave")
#
set_pass0_restoreFile("auto_settings_zyla.sav", "P=BL7C:")
set_pass1_restoreFile("auto_settings_zyla.sav", "P=BL7C:")
#
#set_requestfile_path("$(TOP)/iocBoot/$(IOC)", "")
