#import "include/irime_logging.h"
#include <glog/logging.h>
#include <algorithm>
#include <mutex>

namespace {
class DiagnosticSink final : public google::LogSink {
 public:
  void setHandler(void (^handler)(NSInteger, NSString *)) {
    std::lock_guard<std::mutex> lock(mutex_);
    handler_ = [handler copy];
  }

  void send(google::LogSeverity severity, const char *, const char *file,
            int line, const google::LogMessageTime &, const char *message,
            size_t size) override {
    if (severity < google::GLOG_WARNING) return;
    @autoreleasepool {
      void (^handler)(NSInteger, NSString *);
      {
        std::lock_guard<std::mutex> lock(mutex_);
        handler = handler_;
      }
      if (!handler) return;
      size_t length = std::min(size, size_t(4096));
      NSString *text = nil;
      // A byte cap may split the final UTF-8 scalar; preserve the valid prefix.
      for (size_t trim = 0; trim <= 3 && trim <= length && !text; ++trim) {
        text = [[NSString alloc] initWithBytes:message length:length - trim encoding:NSUTF8StringEncoding];
      }
      if (!text) text = @"[Native log truncated at UTF-8 boundary]";
      handler(severity, [NSString stringWithFormat:@"%s:%d %@", file, line, text]);
    }
  }

 private:
  std::mutex mutex_;
  void (^handler_)(NSInteger, NSString *) = nil;
};
}

@implementation IRimeLogCapture
+ (void)installHandler:(void (^)(NSInteger, NSString *))handler {
  static std::once_flag once;
  static DiagnosticSink sink;
  std::call_once(once, [] {
    [IRimeLogCapture disableFileLogging];
    google::AddLogSink(&sink);
  });
  sink.setHandler(handler);
}

+ (void)disableFileLogging {
  // RIME resets alsologtostderr during setup. Apply this policy both before
  // setup and immediately afterward, before any engine workers are running.
  FLAGS_alsologtostderr = false;
  FLAGS_logtostderr = false;
  for (int level = 0; level < google::NUM_SEVERITIES; ++level) {
    google::SetLogDestination(static_cast<google::LogSeverity>(level), "");
    google::SetLogSymlink(static_cast<google::LogSeverity>(level), "");
  }
  google::SetStderrLogging(google::GLOG_FATAL);
}
@end
