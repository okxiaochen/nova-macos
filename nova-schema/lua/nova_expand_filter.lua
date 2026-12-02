-- nova_expand_filter -- 「始终展开当前词的备选」（Rime 选项 expand_alts，nova-macos#33）。
-- nova_sentences 打开这个选项时给最后一个词块列出备选（标记 o），但 nova_lm_filter（GPT-2）会重排树里的备选：
-- 不橙、不紫、不是简拼的块的备选都去掉。这里在它之后，按 nova_sentences 留下的原树（nova_expand_tree）
-- 把最后一个词块的备选补回来。没有 GPT-2 插件、或者 GPT-2 已经留着时什么也不改。
-- 不改的情况：选项关着、有焦点块（这时显示焦点块自己的分页备选）、打了辅助码、有改错行、
-- 原树的最后一块没有备选、两棵树的最后一块范围对不上。
-- 编号：没有焦点时所有块共用 1–9，按块的顺序数（nova_tree_keys 的 find_choice），最后一块排在最后，
-- 放不下时少给几个。
-- 要在 nova_lm_filter 之后、nova_pairs_filter 之前：后者把单字组词学到的词放进第一块，会自己让出编号。

local MAX_LABELS = 9  -- 和 nova_sentences、nova_lm、nova_pairs_filter 一样

local function split(s, sep)
    local parts = {}
    for part in (s .. sep):gmatch("(.-)" .. sep) do parts[#parts + 1] = part end
    return parts
end

-- 标记里 a（块的年龄）之前的部分和之后的部分。
local function head_of(flags)
    local at = flags:find("a", 1, true)
    return at and flags:sub(1, at - 1) or flags, at and flags:sub(at) or ""
end

local function text_of(field) return split(field, "\31")[1] end

local function restore(tree, saved)
    if tree == "" or tree == "\n" or saved == "" or saved == "\n" then return nil end
    local lines = split(tree, "\n")
    local blocks = {}
    for i, line in ipairs(lines) do
        local fields = split(line, "\t")
        local head = head_of(fields[1])
        if head:find("[ftx]") then return nil end
        blocks[i] = fields
    end
    local old_lines = split(saved, "\n")
    local old = split(old_lines[#old_lines], "\t")
    local last = blocks[#blocks]
    local head, tail = head_of(last[1])
    if #old <= 5 or not head_of(old[1]):find("o", 1, true) then return nil end
    if head:find("o", 1, true) or old[2] ~= last[2] or old[3] ~= last[3] then return nil end
    -- 别的块已经用掉的编号。
    local used = 0
    for i = 1, #blocks - 1 do
        if head_of(blocks[i][1]):find("o", 1, true) then used = used + #blocks[i] - 5 end
    end
    -- GPT-2 可能换了这块的词（repick）：现在的词不再列为备选，原来的词照样列着。
    local own, seen, alts = text_of(last[5]), {}, {}
    for k = 6, #old do
        local text = text_of(old[k])
        if text ~= own and not seen[text] and used + #alts < MAX_LABELS then
            seen[text] = true
            alts[#alts + 1] = old[k]
        end
    end
    if #alts == 0 then return nil end
    local fields = { head .. "o" .. tail }
    for k = 2, 5 do fields[k] = last[k] end
    for _, alt in ipairs(alts) do fields[#fields + 1] = alt end
    blocks[#blocks] = fields
    local out = {}
    for i, b in ipairs(blocks) do out[i] = table.concat(b, "\t") end
    return table.concat(out, "\n")
end

-- 树是上游吐出第一个候选时写好的（nova_sentences 写，nova_lm_filter 改），所以拿到第一个候选后再改。
local function func(input, env)
    local ctx = env.engine.context
    local first = true
    for cand in input:iter() do
        if first then
            first = false
            if ctx:get_option("expand_alts") and ctx:get_property("nova_tree_input") == ctx.input then
                local ok, tree = pcall(restore, ctx:get_property("nova_tree") or "", ctx:get_property("nova_expand_tree") or "")
                if ok and tree then
                    ctx:set_property("nova_tree", tree)
                elseif not ok then
                    log.error("nova_expand_filter: " .. tostring(tree))
                end
            end
        end
        yield(cand)
    end
end

return { func = func, _restore = restore }
