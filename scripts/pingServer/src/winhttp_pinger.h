#pragma once

#include <windows.h>
#include <winhttp.h>

#include "pinger.h"

class WinHttpPinger final : public Pinger
{
public:
    WinHttpPinger();
    ~WinHttpPinger() override;

    bool available() const override;
    bool ping(const Endpoint& endpoint, std::uint32_t timeoutMs, std::uint32_t& latencyMs) override;

private:
    using OpenFn = HINTERNET(WINAPI*)(LPCWSTR, DWORD, LPCWSTR, LPCWSTR, DWORD);
    using ConnectFn = HINTERNET(WINAPI*)(HINTERNET, LPCWSTR, INTERNET_PORT, DWORD);
    using OpenRequestFn = HINTERNET(WINAPI*)(HINTERNET, LPCWSTR, LPCWSTR, LPCWSTR, LPCWSTR, LPCWSTR*, DWORD);
    using SetTimeoutsFn = BOOL(WINAPI*)(HINTERNET, int, int, int, int);
    using SendRequestFn = BOOL(WINAPI*)(HINTERNET, LPCWSTR, DWORD, LPVOID, DWORD, DWORD, DWORD_PTR);
    using ReceiveResponseFn = BOOL(WINAPI*)(HINTERNET, LPVOID);
    using QueryHeadersFn = BOOL(WINAPI*)(HINTERNET, DWORD, LPCWSTR, LPVOID, LPDWORD, LPDWORD);
    using CloseHandleFn = BOOL(WINAPI*)(HINTERNET);

    struct Api
    {
        OpenFn open = nullptr;
        ConnectFn connect = nullptr;
        OpenRequestFn openRequest = nullptr;
        SetTimeoutsFn setTimeouts = nullptr;
        SendRequestFn sendRequest = nullptr;
        ReceiveResponseFn receiveResponse = nullptr;
        QueryHeadersFn queryHeaders = nullptr;
        CloseHandleFn closeHandle = nullptr;
    };

    class Handle
    {
    public:
        Handle() = default;
        Handle(HINTERNET handle, CloseHandleFn close);
        Handle(const Handle&) = delete;
        Handle& operator=(const Handle&) = delete;
        ~Handle();

        HINTERNET get() const;
        explicit operator bool() const;

    private:
        HINTERNET handle_ = nullptr;
        CloseHandleFn close_ = nullptr;
    };

    static std::wstring toWide(const std::string& value);
    bool load();

    HMODULE module_ = nullptr;
    Api api_;
};
