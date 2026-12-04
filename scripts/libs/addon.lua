local vector3d = require("vector3d")


function isBotInAnyVehicle()
	return getBotVehicle() ~= 0
end

function sendSpawnRequest()
	bitStream.new():sendRPC(129)
end

function sendDialogResponse(id, button, list, input)
	print("send dialog response:", id, button, list, input)
	local bs = bitStream.new()
	bs:writeUInt16(id)
	bs:writeUInt8(button)
	bs:writeUInt16(list)
	bs:writeUInt8(input:len())
	bs:writeString(input)
	bs:sendRPC(62)
end

function sendClickTextdraw(id)
	assert(type(id) == "number", "number expected, got "..type(id))
	local bs = bitStream.new()
	bs:writeUInt16(id)
	bs:sendRPC(83)
end

function sendPickedUpPickup(id)
	assert(type(id) == "number", "number expected, got "..type(id))
	local bs = bitStream.new()
	bs:writeUInt32(id)
	bs:sendRPC(131)
end

function sendVehicleEnter(id, passenger)
	assert(type(id) == "number", "number expected, got "..type(id))
	local bs = bitStream.new()
	bs:writeUInt16(id)
	bs:writeBool8(passenger)
	bs:sendRPC(26)
end

function sendVehicleExit(id)
	assert(type(id) == "number", "number expected, got "..type(id))
	local bs = bitStream.new()
	bs:writeUInt16(id)
	bs:sendRPC(154)
end

function sendTargetUpdate(object, vehicle, player, actor)
	local bs = bitStream.new()
	bs:writeUInt16(object)
	bs:writeUInt16(vehicle)
	bs:writeUInt16(player)
	bs:writeUInt16(actor)
	bs:sendRPC(168)
end

-------- random --------

local default_charset = "qwertyuiopasdfghjklzxcvbnmQWERTYUIOPASDFGHJKLZXCVBNM1234567890"
function randomString(length, charset)
	if not charset then charset = default_charset end
	local ret = {}
	local r
	for i = 1, length do
		r = math.random(1, #charset)
		table.insert(ret, charset:sub(r, r))
	end
	return table.concat(ret)
end

function getRandomElement(t)
	return t[math.random(1, #t)]
end

------- bitstream ------

function bitStream:readString8()
	return self:readString(self:readUInt8())
end

function bitStream:writeString8(v)
	assert(type(v) == "string", "string expected, got "..type(v))
	self:writeUInt8(v:len())
	self:writeString(v)
end

function bitStream:readBool8()
	return (self:readUInt8() ~= 0)
end

function bitStream:writeBool8(v)
	self:writeUInt8(v and 1 or 0)
end

function bitStream:writeArray(v)
	assert(type(v) == "table", "table expected, got "..type(v))
	for _, byte in ipairs(v) do
		assert(type(byte) == "number", "number expected, got "..type(byte))
		self:writeUInt8(byte)
	end
end

function bitStream:writeVector3(v)
	assert(type(v) == "table", "table expected, got "..type(v))
	self:writeFloat(v.x)
	self:writeFloat(v.y)
	self:writeFloat(v.z)
end

function bitStream:readVector3()
	local vec = vector3d()
	vec.x = self:readFloat()
	vec.y = self:readFloat()
	vec.z = self:readFloat()
	return vec
end

---------------- MATH ----------------

local deg2rad = (math.pi * 2) / 360

function math.clamp(n, min, max)
	return math.min(max, (math.max(n, min)))
end

function getHeadingBetweenTwoPoints(x1, y1, x2, y2)
	local theta = math.atan2(x2 - x1, y1 - y2)
	if theta < 0 then
		theta = theta + 6.2831853071795865
	end
	local beta = 57.2957795130823209 * theta
	return beta < 180 and beta + 180 or beta - 180
end

function getDistanceBetweenCoords3d(from, to)
	return math.sqrt(math.pow(to.x - from.x, 2) + math.pow(to.y - from.y, 2) + math.pow(to.z - from.z, 2))
end

function getDistanceBetweenCoords2d(x1, y1, x2, y2)
	return math.sqrt(math.pow(x2 - x1, 2) + math.pow(y2 - y1, 2))
end

function getClosestPoint(coords, from)
	if not from then from = vector3d(getBotPosition()) end
	local closest, min_dist
	for k, v in ipairs(coords) do
		local dist = getDistanceBetweenCoords3d(from, v)
		if not closest or dist < min_dist then
			closest = v
			min_dist = dist
		end
	end
	return closest
end

function getVelocity(from, to, speed)
	local vec = to - from
	local dist = getDistanceBetweenCoords3d(from, to)
	return vector3d(vec.x / dist * speed, vec.y / dist * speed, vec.z / dist * speed)
end

-- https://github.com/openmultiplayer/open.mp/blob/master/SDK/include/gtaquat.hpp
function quat(w, x, y, z)
	local EPSILON = 0.00000202655792236328125
	local mt = {}
	local obj = {
		w = w or 1.0,
		x = x or 0.0,
		y = y or 0.0,
		z = z or 0.0,
	}

	function obj:get()
		return self.w, self.x, self.y, self.z
	end

	function obj:getData()
		return { [0] = self.w, [1] = self.x, [2] = self.y, [3] = self.z }
	end

	function obj:fromEuler(a)
		assert(type(a) == "table", "vector3d expected, got "..type(a))
		local radians = a * deg2rad
		local c = vector3d(math.cos(radians.x * -0.5), math.cos(radians.y * -0.5), math.cos(radians.z * -0.5))
		local s = vector3d(math.sin(radians.x * -0.5), math.sin(radians.y * -0.5), math.sin(radians.z * -0.5))

		self.w = c.x * c.y * c.z + s.x * s.y * s.z
		self.x = c.x * s.y * s.z + s.x * c.y * c.z
		self.y = c.x * s.y * c.z - s.x * c.y * s.z
		self.z = c.x * c.y * s.z - s.x * s.y * c.z
	end
	
	
	function obj:toEuler()
		local temp = 2 * self.y * self.z - 2 * self.x * self.w
		local rx, ry, rz

		if temp >= 1.0 - EPSILON then
			rx = 90.0
			ry = -math.deg(math.atan2(math.clamp(self.y, -1.0, 1.0), math.clamp(self.w, -1.0, 1.0)))
			rz = -math.deg(math.atan2(math.clamp(self.z, -1.0, 1.0), math.clamp(self.w, -1.0, 1.0)))
		elseif -temp >= 1.0 - EPSILON then
			rx = -90.0
			ry = -math.deg(math.atan2(math.clamp(self.y, -1.0, 1.0), math.clamp(self.w, -1.0, 1.0)))
			rz = -math.deg(math.atan2(math.clamp(self.z, -1.0, 1.0), math.clamp(self.w, -1.0, 1.0)))
		else
			rx = math.deg(math.asin(math.clamp(temp, -1.0, 1.0)))
			ry = -math.deg(math.atan2(math.clamp(self.x * self.z + self.y * self.w, -1.0, 1.0), math.clamp(0.5 - self.x * self.x - self.y * self.y, -1.0, 1.0)))
			rz = -math.deg(math.atan2(math.clamp(self.x * self.y + self.z * self.w, -1.0, 1.0), math.clamp(0.5 - self.x * self.x - self.z * self.z, -1.0, 1.0)))
		end

		return vector3d(math.fmod(rx, 360.0), math.fmod(ry, 360.0), math.fmod(rz, 360.0))
	end

	function obj:faceTo(to, from --[[, vertical]]) -- vertical is not implemented yet...
		assert(type(to) == "table", "vector3d expected, got "..type(to))
		if not from then from = vector3d(getBotPosition()) end
		local a = getHeadingBetweenTwoPoints(from.x, from.y, to.x, to.y)
		self:fromEuler(vector3d(0.0, 0.0, a))
	end

	setmetatable(obj, mt)
	return obj
end


function faceBotTo(target)
	local q = quat()
	q:faceTo(target)
	setBotQuaternion(q:get())
end


---------------- TASKS ----------------

local count = 0
local tasks = {}

function wait(time, time2)
	local t = time2 and math.random(time, time2) or time
	coroutine.yield(t / 1000)
end

function newTask(f, halted, ...)
	assert(type(f) == "function", "function expected, got "..type(f))
	count = count + 1
	tasks[count] = {
		id = count,
		f = coroutine.create(f),
		wake_time = type(halted) == "number" and os.clock() + halted / 1000 or os.clock(),
		halted = type(halted) == "boolean" and halted or false,
		args = {...},
		started = false,

		isAlive = function(self)
			return tasks[self.id] ~= nil
		end,
		isHalted = function(self)
			return self.halted
		end,
		halt = function(self)
			self.halted = true
		end,
		resume = function(self)
			self.halted = false
		end,
		kill = function(self)
			tasks[self.id] = nil
		end,
		tick = function(self)
			if self.halted or self.wake_time > os.clock() then
				return
			end

			local status = coroutine.status(self.f)
			if status == "dead" then
				self:kill()
				return
			elseif status ~= "suspended" then
				return
			end

			local resumed, delay
			if self.started then
				resumed, delay = coroutine.resume(self.f)
			else
				self.started = true
				resumed, delay = coroutine.resume(self.f, table.unpack(self.args))
			end

			if not resumed then
				self:kill()
				error(delay, 2)
			end

			if coroutine.status(self.f) == "dead" then
				self:kill()
				return
			end

			if type(delay) == "number" then
				self.wake_time = os.clock() + delay
			end
		end
	}
	return tasks[count]
end

function clearTasks()
	tasks = {}
end

registerHandler("onUpdate", function()
	local snapshot = {}
	for _, task in pairs(tasks) do
		snapshot[#snapshot + 1] = task
	end
	for _, task in ipairs(snapshot) do
		task:tick()
	end
end)