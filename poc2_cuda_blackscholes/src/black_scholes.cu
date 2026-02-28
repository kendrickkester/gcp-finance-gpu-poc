#include <cuda_runtime.h>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <iostream>
#include <random>
#include <string>
#include <vector>
#include <chrono>

#define CUDA_CHECK(call) do {                                         \
  cudaError_t err = (call);                                           \
  if (err != cudaSuccess) {                                           \
    std::cerr << "CUDA error: " << cudaGetErrorString(err)            \
              << " at " << __FILE__ << ":" << __LINE__ << std::endl; \
    std::exit(1);                                                     \
  }                                                                   \
} while(0)

static inline float cndf_host(float x) {
  const float inv_sqrt_2pi = 0.3989422804014327f;
  float k = 1.0f / (1.0f + 0.2316419f * std::fabs(x));
  float k2 = k * k;
  float k3 = k2 * k;
  float k4 = k3 * k;
  float k5 = k4 * k;
  float poly = 0.319381530f * k + (-0.356563782f) * k2 + 1.781477937f * k3
             + (-1.821255978f) * k4 + 1.330274429f * k5;
  float approx = 1.0f - inv_sqrt_2pi * std::exp(-0.5f * x * x) * poly;
  return (x < 0.0f) ? (1.0f - approx) : approx;
}

__device__ __forceinline__ float cndf_dev(float x) {
  const float inv_sqrt_2pi = 0.3989422804014327f;
  float ax = fabsf(x);
  float k = 1.0f / (1.0f + 0.2316419f * ax);
  float k2 = k * k;
  float k3 = k2 * k;
  float k4 = k3 * k;
  float k5 = k4 * k;
  float poly = 0.319381530f * k + (-0.356563782f) * k2 + 1.781477937f * k3
             + (-1.821255978f) * k4 + 1.330274429f * k5;
  float approx = 1.0f - inv_sqrt_2pi * __expf(-0.5f * x * x) * poly;
  return (x < 0.0f) ? (1.0f - approx) : approx;
}

struct Inputs {
  float S;
  float K;
  float r;
  float v;
  float T;
};

static void black_scholes_cpu(const std::vector<Inputs>& in, std::vector<float>& out_call) {
  for (size_t i = 0; i < in.size(); i++) {
    float S = in[i].S;
    float K = in[i].K;
    float r = in[i].r;
    float v = in[i].v;
    float T = in[i].T;

    float sqrtT = std::sqrt(T);
    float d1 = (std::log(S / K) + (r + 0.5f * v * v) * T) / (v * sqrtT);
    float d2 = d1 - v * sqrtT;

    float cnd1 = cndf_host(d1);
    float cnd2 = cndf_host(d2);

    float call = S * cnd1 - K * std::exp(-r * T) * cnd2;
    out_call[i] = call;
  }
}

__global__ void black_scholes_kernel_naive(const Inputs* __restrict__ in, float* __restrict__ out_call, int n) {
  int idx = blockIdx.x * blockDim.x + threadIdx.x;
  if (idx >= n) return;

  float S = in[idx].S;
  float K = in[idx].K;
  float r = in[idx].r;
  float v = in[idx].v;
  float T = in[idx].T;

  float sqrtT = sqrtf(T);
  float d1 = (logf(S / K) + (r + 0.5f * v * v) * T) / (v * sqrtT);
  float d2 = d1 - v * sqrtT;

  float cnd1 = cndf_dev(d1);
  float cnd2 = cndf_dev(d2);

  float call = S * cnd1 - K * __expf(-r * T) * cnd2;
  out_call[idx] = call;
}

__global__ void black_scholes_kernel_opt(const Inputs* __restrict__ in, float* __restrict__ out_call, int n) {
  int idx = blockIdx.x * blockDim.x + threadIdx.x;
  if (idx >= n) return;

  Inputs x = in[idx];

  float sqrtT = sqrtf(x.T);
  float vSqrtT = x.v * sqrtT;
  float logSK = logf(x.S / x.K);
  float d1 = (logSK + (x.r + 0.5f * x.v * x.v) * x.T) / vSqrtT;
  float d2 = d1 - vSqrtT;

  float cnd1 = cndf_dev(d1);
  float cnd2 = cndf_dev(d2);

  float disc = __expf(-x.r * x.T);
  out_call[idx] = x.S * cnd1 - x.K * disc * cnd2;
}

static void usage() {
  std::cout << "Usage: black_scholes [--n N] [--iters I] [--kernel naive|opt]\n";
}

int main(int argc, char** argv) {
  int n = 20'000'000;
  int iters = 20;
  std::string kernel = "naive";

  for (int i = 1; i < argc; i++) {
    std::string a = argv[i];
    if (a == "--n" && i + 1 < argc) n = std::stoi(argv[++i]);
    else if (a == "--iters" && i + 1 < argc) iters = std::stoi(argv[++i]);
    else if (a == "--kernel" && i + 1 < argc) kernel = argv[++i];
    else if (a == "--help") { usage(); return 0; }
    else { std::cerr << "Unknown arg: " << a << "\n"; usage(); return 2; }
  }

  std::cout << "n=" << n << " iters=" << iters << " kernel=" << kernel << "\n";

  std::mt19937 rng(123);
  std::uniform_real_distribution<float> spot(50.0f, 150.0f);
  std::uniform_real_distribution<float> strike(50.0f, 150.0f);
  std::uniform_real_distribution<float> rate(0.00f, 0.05f);
  std::uniform_real_distribution<float> vol(0.05f, 0.60f);
  std::uniform_real_distribution<float> mat(0.10f, 2.00f);

  std::vector<Inputs> h_in(n);
  for (int i = 0; i < n; i++) {
    h_in[i] = Inputs{spot(rng), strike(rng), rate(rng), vol(rng), mat(rng)};
  }

  const int ref_n = std::min(n, 200000);
  std::vector<float> h_out_cpu(ref_n);
  {
    auto t0 = std::chrono::high_resolution_clock::now();
    black_scholes_cpu(std::vector<Inputs>(h_in.begin(), h_in.begin() + ref_n), h_out_cpu);
    auto t1 = std::chrono::high_resolution_clock::now();
    double ms = std::chrono::duration<double, std::milli>(t1 - t0).count();
    std::cout << "CPU reference (" << ref_n << " options) ms=" << ms << "\n";
  }

  Inputs* d_in = nullptr;
  float* d_out = nullptr;
  CUDA_CHECK(cudaMalloc(&d_in, sizeof(Inputs) * (size_t)n));
  CUDA_CHECK(cudaMalloc(&d_out, sizeof(float) * (size_t)n));

  CUDA_CHECK(cudaMemcpy(d_in, h_in.data(), sizeof(Inputs) * (size_t)n, cudaMemcpyHostToDevice));

  int block = 256;
  int grid = (n + block - 1) / block;

  if (kernel == "naive") black_scholes_kernel_naive<<<grid, block>>>(d_in, d_out, n);
  else black_scholes_kernel_opt<<<grid, block>>>(d_in, d_out, n);
  CUDA_CHECK(cudaGetLastError());
  CUDA_CHECK(cudaDeviceSynchronize());

  cudaEvent_t start, stop;
  CUDA_CHECK(cudaEventCreate(&start));
  CUDA_CHECK(cudaEventCreate(&stop));

  CUDA_CHECK(cudaEventRecord(start));
  for (int i = 0; i < iters; i++) {
    if (kernel == "naive") black_scholes_kernel_naive<<<grid, block>>>(d_in, d_out, n);
    else black_scholes_kernel_opt<<<grid, block>>>(d_in, d_out, n);
  }
  CUDA_CHECK(cudaGetLastError());
  CUDA_CHECK(cudaEventRecord(stop));
  CUDA_CHECK(cudaEventSynchronize(stop));

  float ms = 0.0f;
  CUDA_CHECK(cudaEventElapsedTime(&ms, start, stop));
  float avg_ms = ms / (float)iters;

  std::cout << "GPU avg kernel time per iter (ms): " << avg_ms << "\n";
  std::cout << "GPU throughput (M options/s): " << (n / (avg_ms / 1000.0f)) / 1e6f << "\n";

  std::vector<float> h_out_gpu(ref_n);
  CUDA_CHECK(cudaMemcpy(h_out_gpu.data(), d_out, sizeof(float) * (size_t)ref_n, cudaMemcpyDeviceToHost));

  float max_rel_err = 0.0f;
  for (int i = 0; i < ref_n; i++) {
    float ref = h_out_cpu[i];
    float got = h_out_gpu[i];
    float denom = std::max(1e-6f, std::fabs(ref));
    float rel = std::fabs(ref - got) / denom;
    max_rel_err = std::max(max_rel_err, rel);
  }
  std::cout << "Max relative error on " << ref_n << " samples: " << max_rel_err << "\n";

  CUDA_CHECK(cudaEventDestroy(start));
  CUDA_CHECK(cudaEventDestroy(stop));
  CUDA_CHECK(cudaFree(d_in));
  CUDA_CHECK(cudaFree(d_out));
  return 0;
}