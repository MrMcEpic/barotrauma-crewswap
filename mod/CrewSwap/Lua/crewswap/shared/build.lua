return {
  BUILD = '0.9.0-beta',
  MODVERSION = '0.9.0',
  -- Barotrauma version (GameMain.Version), dotted-prefix match; a mismatch switches the mod off.
  EXPECT_GAME = '1.15.34',
  -- The LuaCsForBarotrauma content package modversion (its filelist.xml), compared exactly;
  -- a mismatch only warns.
  EXPECT_LUACS = '1.0.122',
  -- The Home & Harbor DLC content package modversion (DLC/Home & Harbor/filelist.xml), dotted-prefix
  -- match; a mismatch only warns (its code ships with the game build).
  EXPECT_HH = '1.28.1',
}
