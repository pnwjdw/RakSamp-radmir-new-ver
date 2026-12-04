#include "winhttp_pinger.h"

#include <chrono>
#include <string>

namespace
{
    template <typename T>
    bool resolve(HMODULE module, const char* name, T& target)
    {
        target = reinterpret_cast<T>(GetProcAddress(module, name));
        return target != nullptr;
    }
}

std::wstring WinHttpPinger::toWide(const std::string& value)
{
    if (value.empty())
    {
        return {};
    }

    const int size = MultiByteToWideChar(CP_UTF8, 0, value.data(), static_cast<int>(value.size()), nullptr, 0);
    if (size <= 0)
    {
        return {};
    }

    std::wstring result(static_cast<std::size_t>(size), L'\0');
    MultiByteToWideChar(CP_UTF8, 0, value.data(), static_cast<int>(value.size()), result.data(), size);
    return result;
}

WinHttpPinger::Handle::Handle(HINTERNET handle, CloseHandleFn close)
    : handle_(handle), close_(close)
{
}

WinHttpPinger::Handle::~Handle()
{
    if (handle_ != nullptr && close_ != nullptr)
    {
        close_(handle_);
    }
}

HINTERNET WinHttpPinger::Handle::get() const
{
    return handle_;
}

WinHttpPinger::Handle::operator bool() const
{
    return handle_ != nullptr;
}

WinHttpPinger::WinHttpPinger()
{
    load();
}

WinHttpPinger::~WinHttpPinger()
{
    if (module_ != nullptr)
    {
        FreeLibrary(module_);
    }
}

bool WinHttpPinger::load()
{
    module_ = LoadLibraryW(L"winhttp.dll");
    if (module_ == nullptr)
    {
        return false;
    }

    const bool loaded =
        resolve(module_, "WinHttpOpen", api_.open) &&
        resolve(module_, "WinHttpConnect", api_.connect) &&
        resolve(module_, "WinHttpOpenRequest", api_.openRequest) &&
        resolve(module_, "WinHttpSetTimeouts", api_.setTimeouts) &&
        resolve(module_, "WinHttpSendRequest", api_.sendRequest) &&
        resolve(module_, "WinHttpReceiveResponse", api_.receiveResponse) &&
        resolve(module_, "WinHttpQueryHeaders", api_.queryHeaders) &&
        resolve(module_, "WinHttpCloseHandle", api_.closeHandle);

    if (!loaded)
    {
        FreeLibrary(module_);
        module_ = nullptr;
        api_ = {};
    }

    return loaded;
}

bool WinHttpPinger::available() const
{
    return module_ != nullptr;
}

bool WinHttpPinger::ping(const Endpoint& endpoint, std::uint32_t timeoutMs, std::uint32_t& latencyMs)
{
    if (!available())
    {
        return false;
    }

    const std::wstring host = toWide(endpoint.host);
    if (host.empty())
    {
        return false;
    }

    const auto started = std::chrono::steady_clock::now();

    Handle session(
        api_.open(L"pingServer/1.0", WINHTTP_ACCESS_TYPE_NO_PROXY, WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0),
        api_.closeHandle);
    if (!session)
    {
        return false;
    }

    api_.setTimeouts(
        session.get(),
        static_cast<int>(timeoutMs),
        static_cast<int>(timeoutMs),
        static_cast<int>(timeoutMs),
        static_cast<int>(timeoutMs));

    Handle connection(api_.connect(session.get(), host.c_str(), endpoint.port, 0), api_.closeHandle);
    if (!connection)
    {
        return false;
    }

    Handle request(
        api_.openRequest(
            connection.get(),
            L"GET",
            L"/",
            nullptr,
            WINHTTP_NO_REFERER,
            WINHTTP_DEFAULT_ACCEPT_TYPES,
            0),
        api_.closeHandle);
    if (!request)
    {
        return false;
    }

    if (!api_.sendRequest(request.get(), WINHTTP_NO_ADDITIONAL_HEADERS, 0, WINHTTP_NO_REQUEST_DATA, 0, 0, 0))
    {
        return false;
    }

    if (!api_.receiveResponse(request.get(), nullptr))
    {
        return false;
    }

    DWORD status = 0;
    DWORD size = sizeof(status);
    if (!api_.queryHeaders(
            request.get(),
            WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER,
            WINHTTP_HEADER_NAME_BY_INDEX,
            &status,
            &size,
            WINHTTP_NO_HEADER_INDEX))
    {
        return false;
    }

    const auto finished = std::chrono::steady_clock::now();
    latencyMs = static_cast<std::uint32_t>(std::chrono::duration_cast<std::chrono::milliseconds>(finished - started).count());

    return status >= 200 && status < 300;
}


