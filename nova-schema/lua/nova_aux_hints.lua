-- nova_aux_hints -- 在候选旁边显示单字的辅助码（设置 → 外观 →「在候选旁显示辅助码」，Rime 选项 aux_hints）。
--
-- 辅助码是字形：每个字两个字母，比如「咁」是 口(k) + 甘(g) = KG，打 gjK 或 gjKG 就只剩它。
-- 形码只跟字有关，和读音、打法（全拼、双拼）无关。这里用词库的反查表（nova_wx.reverse.bin）查：
-- 词库的编码是 `音节;形码`（gj;kg），取分号后面两个字母，大写显示。换了小鹤、墨奇形码时词库跟着换，查到的就是那一套。
--
-- 列表（横排、按 = 打开的列表）：单字候选的注释写成形码。
-- 词块树：树的格式经过 GPT-2 插件，不能加字段；这里把树上出现的单字和形码写进属性 nova_aux_hints
-- （每行 `字<Tab>形码`），前端交给 nova-ui，画在备选的字右边（nova_ui_assemble 的 prop_aux_hints）。
-- 只给单字：词的形码是每个字的形码，打的时候也是一个音节一个音节地加，看单字就够了。
local OPTION = "aux_hints"
local PROPERTY = "nova_aux_hints"
local CACHE_LIMIT = 4000

local function init(env)
    local ok, db = pcall(ReverseLookup, "nova_wx")
    env.db = ok and db or nil
    env.cache, env.cached = {}, 0
end

local function aux_of(env, char)
    local hit = env.cache[char]
    if hit ~= nil then return hit or nil end
    local codes = env.db and env.db:lookup(char) or ""
    local aux = codes:match(";(%l%l)")
    if env.cached >= CACHE_LIMIT then env.cache, env.cached = {}, 0 end
    env.cache[char] = aux and aux:upper() or false
    env.cached = env.cached + 1
    return aux and aux:upper() or nil
end

-- 树上出现的单字（块和备选）的形码，每行 `字<Tab>形码`。
local function tree_hints(env, tree)
    local lines, seen = {}, {}
    for line in tree:gmatch("[^\n]+") do
        local index = 0
        for field in line:gmatch("[^\t]+") do
            index = index + 1
            if index >= 5 then
                local text = field:match("^[^\31]*")
                if text ~= "" and not seen[text] and utf8.len(text) == 1 then
                    seen[text] = true
                    local aux = aux_of(env, text)
                    if aux then lines[#lines + 1] = text .. "\t" .. aux end
                end
            end
        end
    end
    return #lines > 0 and table.concat(lines, "\n") .. "\n" or ""
end

local function func(input, env)
    local context = env.engine.context
    if not context:get_option(OPTION) or not env.db then
        if (context:get_property(PROPERTY) or "") ~= "" then context:set_property(PROPERTY, "") end
        for cand in input:iter() do yield(cand) end
        return
    end
    local first = true
    for cand in input:iter() do
        if first then
            first = false
            -- 别的过滤器在第一个候选时已经把树写好了（nova_sentences、nova_lm_filter、nova_expand_filter）。
            local hints = tree_hints(env, context:get_property("nova_tree") or "")
            if hints ~= (context:get_property(PROPERTY) or "") then context:set_property(PROPERTY, hints) end
        end
        if utf8.len(cand.text) == 1 then
            local aux = aux_of(env, cand.text)
            if aux then
                cand.comment = cand.comment == "" and aux or cand.comment .. " " .. aux
            end
        end
        yield(cand)
    end
end

return { init = init, func = func }
