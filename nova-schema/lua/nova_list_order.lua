-- nova_list_order -- 列表模式（Rime 选项 list_mode，设置里候选布局选「横排」）的候选顺序。
--
-- 翻译器给的顺序是：首选整句、nova_sentences 补的几条整句、开头的词（不要、补药）、开头的字。
-- 列表模式没有词块，改最后一个字要么在整句里碰运气，要么先选开头的词、再选后面的字；补的整句有五六条，
-- 开头的词被挤到第二页，看起来就像「做」怎么都选不到（只能先上屏「不要」再单独打）。
-- 这里把开头的词提到首选后面：首选整句、开头的词（到第一个没盖满输入的为止，前面的英文、学到的词照样排着）、
-- 其他整句、其余。树模式不动。要排在 uniquifier 前面（见 nova.schema.yaml）。
local LIST_MODE = "list_mode"

local function func(input, env)
    if not env.engine.context:get_option(LIST_MODE) then
        for cand in input:iter() do yield(cand) end
        return
    end
    local first, held, flushed, done = true, {}, false, false
    local stop
    for cand in input:iter() do
        if first then
            first = false
            stop = cand._end
            yield(cand)
        elseif flushed then
            yield(cand)
        elseif cand.type == "sentence" or (cand._end >= stop and (utf8.len(cand.text) or 0) >= 2
                and cand.type ~= "english" and cand.type ~= "nova_pair") then
            -- 补的整句，和 GPT-2 换过字的整句（类型是原来的 phrase，也盖满整个输入）。英文和学到的词照原位。
            held[#held + 1] = cand
        elseif not done and utf8.len(cand.text) and utf8.len(cand.text) >= 2 then
            yield(cand)
            -- 没盖满输入的是开头的词：提一个就够了，后面的补药、不邀排在整句后面。
            if cand._end < stop then done = true end
        else
            for _, h in ipairs(held) do yield(h) end
            held, flushed = {}, true
            yield(cand)
        end
        if done and not flushed then
            for _, h in ipairs(held) do yield(h) end
            held, flushed = {}, true
        end
    end
    for _, h in ipairs(held) do yield(h) end
end

return { func = func }
