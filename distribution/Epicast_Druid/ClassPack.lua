local name, pack = ...
if Epicast_RegisterClassPack then
    pack.QueueClassModule = Epicast_RegisterClassPack(name, "DRUID", 1, "0.1.0-beta.19")
else
    print("|cffffcc00Epicast:|r Install the matching Epicast core for " .. name .. ".")
end
