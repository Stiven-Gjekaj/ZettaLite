// The connections of the app run on many threads and share one random
// generator. mbedTLS must lock it. With no lock, two threads can get the same
// random bytes, and so two connections can use the same keys. Two threads can
// also free the same memory, and then the app crashes.

#define MBEDTLS_USER_CONFIG_FILE "zl_mbedtls_config.h"
#import "ZLTest.h"
#include "mbedtls/ctr_drbg.h"
#include "mbedtls/entropy.h"

ZL_TEST(test_random_bytes_are_different_on_each_thread) {
    enum { Threads = 8, Reads = 20000, Size = 16 };
    mbedtls_entropy_context entropy;
    mbedtls_ctr_drbg_context random;
    mbedtls_entropy_init(&entropy);
    mbedtls_ctr_drbg_init(&random);
    ZL_EQUAL_INT(mbedtls_ctr_drbg_seed(&random, mbedtls_entropy_func, &entropy, NULL, 0), 0);

    mbedtls_ctr_drbg_context *shared = &random;
    NSMutableData *data = [NSMutableData dataWithLength:Threads * Reads * Size];
    uint8_t *bytes = data.mutableBytes;
    __block int errors = 0;
    NSObject *lock = [NSObject new];
    dispatch_apply(Threads, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^(size_t thread) {
        int failed = 0;
        for (size_t i = 0; i < Reads; i++) {
            if (mbedtls_ctr_drbg_random(shared, bytes + (thread * Reads + i) * Size, Size) != 0) failed++;
        }
        @synchronized (lock) {
            errors += failed;
        }
    });
    ZL_EQUAL_INT(errors, 0);

    NSMutableSet *different = [NSMutableSet setWithCapacity:Threads * Reads];
    for (size_t i = 0; i < Threads * Reads; i++) {
        [different addObject:[NSData dataWithBytes:bytes + i * Size length:Size]];
    }
    ZL_EQUAL_INT(different.count, Threads * Reads);
    mbedtls_ctr_drbg_free(&random);
    mbedtls_entropy_free(&entropy);
}
