# typed: strict

module AllowedFileTypes
  IMAGE_MAX_SIZES = T.let(
    %w[
      image/jpeg image/png image/gif image/webp
      image/heic image/heif image/avif
    ].to_h { [it, 50.megabytes] }.freeze,
    T::Hash[String, Integer]
  )

  VIDEO_MAX_SIZES = T.let(
    %w[video/mp4 video/webm video/quicktime]
      .to_h { [it, 50.gigabytes] }
      .freeze,
    T::Hash[String, Integer]
  )
end
