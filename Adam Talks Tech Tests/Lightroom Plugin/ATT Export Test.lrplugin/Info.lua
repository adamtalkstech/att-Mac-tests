-- ATT Export Test: Lightroom Classic times its own exports (500 / 200 / 50, back to back).
-- Installed and started by Tools/att-lr-exports.zsh. Nov 30 2026.
return {
  LrSdkVersion = 10.0,
  LrSdkMinimumVersion = 6.0,
  LrToolkitIdentifier = 'tech.adamtalks.exporttest',
  LrPluginName = 'ATT Export Test',
  LrLibraryMenuItems = {
    { title = 'ATT Export Test (500 / 200 / 50)', file = 'ATTExportTest.lua' },
  },
  LrExportMenuItems = {
    { title = 'ATT Export Test (500 / 200 / 50)', file = 'ATTExportTest.lua' },
  },
  VERSION = { major = 1, minor = 3, revision = 0, build = 4 },
}
