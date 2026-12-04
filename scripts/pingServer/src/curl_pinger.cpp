#include "curl_pinger.h"

#include <chrono>
#include <mutex>
#include <string>

#include <curl/curl.h>

namespace
{
    std::once_flag globalOnce;
    CURLcode globalResult = CURLE_FAILED_INIT;

    void initialize()
    {
        globalResult = curl_global_init(CURL_GLOBAL_DEFAULT);
    }
}

CurlPinger::CurlPinger()
{
    std::call_once(globalOnce, initialize);
    initialized_ = globalResult == CURLE_OK;
}

CurlPinger::~CurlPinger() = default;

bool CurlPinger::available() const
{
    return initialized_;
}

std::size_t CurlPinger::discard(char*, std::size_t size, std::size_t count, void*)
{
    return size * count;
}

bool CurlPinger::ping(const Endpoint& endpoint, std::uint32_t timeoutMs, std::uint32_t& latencyMs)
{
    if (!available())
    {
        return false;
    }

    CURL* handle = curl_easy_init();
    if (handle == nullptr)
    {
        return false;
    }

    const std::string url = "http://" + endpoint.host + ":" + std::to_string(endpoint.port) + "/";
    const auto started = std::chrono::steady_clock::now();

    curl_easy_setopt(handle, CURLOPT_URL, url.c_str());
    curl_easy_setopt(handle, CURLOPT_USERAGENT, "pingServer/1.0");
    curl_easy_setopt(handle, CURLOPT_TIMEOUT_MS, static_cast<long>(timeoutMs));
    curl_easy_setopt(handle, CURLOPT_CONNECTTIMEOUT_MS, static_cast<long>(timeoutMs));
    curl_easy_setopt(handle, CURLOPT_NOSIGNAL, 1L);
    curl_easy_setopt(handle, CURLOPT_FOLLOWLOCATION, 0L);
    curl_easy_setopt(handle, CURLOPT_WRITEFUNCTION, &CurlPinger::discard);

    const CURLcode result = curl_easy_perform(handle);

    long status = 0;
    curl_easy_getinfo(handle, CURLINFO_RESPONSE_CODE, &status);

    const auto finished = std::chrono::steady_clock::now();
    latencyMs = static_cast<std::uint32_t>(std::chrono::duration_cast<std::chrono::milliseconds>(finished - started).count());

    curl_easy_cleanup(handle);

    return result == CURLE_OK && status >= 200 && status < 300;
}

