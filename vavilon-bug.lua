-- Vavilon bug-report build: turns on the F9 diagnostic logs, then loads the
-- same main.lua as the normal loadstring. Use this one only when asked to
-- send logs back - the normal build prints nothing to F9.
getgenv().VAVILON_DEBUG = true
loadstring(game:HttpGet("https://raw.githubusercontent.com/erik5612345/Vavilon-GUI/main/main.lua" .. "?v=" .. tick()))()
