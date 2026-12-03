-- nova_picked -- 用户特意选过的词和字（nova-macos#19）。
-- librime 的用户词库每次上屏都会记，普通上屏的「是」「那」也在里面，分不出哪些是用户特意选的；
-- 用户词的权重还会随上屏次数衰减，刚选过的词在整句里常常拼不过词库里的高频词。这里只记用户特意选的：
--   词（2 个字起）：每行一个词。nova_tree_keys 的 write_word 写进来（选过、并过、整段换过备选的）。
--   单字：`编码<Tab>字`，编码是不带辅助码的双拼（zo）。单字常有好几个读音，按编码记，
--         选「坐」不会让别的读音也出「坐」。在树里选过的字、列表模式里改选的字记进来。
-- 用法：nova_sentences 给文字在这里的块打 w 标记，nova_lm_filter 不改它；同一段编码下有选过的词或字时，
-- 整句里这一块换成最近选的那个（prefer）。再选回原来的写法就是它最近，又换回来。
-- 每选一次移到末尾，末尾的最近；超过 MAX_ENTRIES 时丢掉最早的。Shift+Delete 删词时从这里删掉，
-- 见 nova_tree_keys 的 delete_word。文件读写照 nova_words：隔几秒重读，先写临时文件再改名。
local M = {}

local FILE = "nova_picked.txt"
local CHECK_SECONDS = 3
local MAX_ENTRIES = 5000  -- 超过时丢掉最早记的

local list, rank = {}, {}  -- list 按记的先后；rank[行] 是它在 list 里的位置，越大越近
local content, checked

local function char_key(code, text)
    return code .. "\t" .. text
end

local function valid(line)
    local code, char = line:match("^(%l%l)\t([^\t]+)$")
    if code then return utf8.len(char) == 1 and not char:find("[%c]") end
    local count = utf8.len(line)
    return count and count >= 2 and not line:find("[%c]")
end

local function path()
    return rime_api.get_user_data_dir() .. "/" .. FILE
end

local function reindex()
    rank = {}
    for i, line in ipairs(list) do rank[line] = i end
end

local function load(force)
    local now = os.time()
    if not force and checked and now - checked < CHECK_SECONDS then return end
    checked = now
    local file = io.open(path(), "r")
    local data = file and file:read("a") or ""
    if file then file:close() end
    if data == content then return end
    content = data
    -- 同一行出现多次时留最后一次（最近）。
    local all, last = {}, {}
    for line in data:gmatch("[^\r\n]+") do
        if valid(line) then
            all[#all + 1] = line
            last[line] = #all
        end
    end
    list = {}
    for i, line in ipairs(all) do
        if last[line] == i then list[#list + 1] = line end
    end
    reindex()
end

local function save()
    while #list > MAX_ENTRIES do table.remove(list, 1) end
    reindex()
    local data = #list > 0 and table.concat(list, "\n") .. "\n" or ""
    -- 先写到旁边再改名，别的会话不会读到写了一半的文件。
    local temp = path() .. ".tmp"
    local file = io.open(temp, "w")
    if not file then return end
    file:write(data)
    file:close()
    if not os.rename(temp, path()) then os.remove(temp) return end
    content = data
end

local function drop(line)
    local i = rank[line]
    if not i then return false end
    table.remove(list, i)
    return true
end

local function put_line(line)
    if not valid(line) then return end
    load(true)
    -- 已经是最近的一条就不用重写文件。
    if rank[line] and rank[line] == #list then return end
    drop(line)
    list[#list + 1] = line
    save()
end

-- 记一个词（2 个字起），移到末尾。
function M.put(text)
    put_line(text)
end

-- 记一个单字和它的编码（两个小写字母），移到末尾。
function M.put_char(code, text)
    put_line(char_key(code, text))
end

-- 选过的位置，越大越近；没选过是 nil。单字要给编码。
function M.rank(text, code)
    load(false)
    if utf8.len(text) == 1 then
        return code and rank[char_key(code, text)] or nil
    end
    return rank[text]
end

function M.has(text, code)
    return M.rank(text, code) ~= nil
end

-- 删掉这个词（单字给编码）；没有就什么也不做。
function M.remove(text, code)
    load(true)
    local line = utf8.len(text) == 1 and code and char_key(code, text) or text
    if drop(line) then save() end
end

return M
