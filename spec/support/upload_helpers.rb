module UploadHelpers
  SVG_BYTES = %(<svg xmlns="http://www.w3.org/2000/svg"/>)
  PDF_BYTES = "%PDF-1.4\n"
  TIFF_BYTES = "II*\x00"

  def attachable(content_type, filename: "upload", bytes: "fake")
    {io: StringIO.new(bytes), filename:, content_type:}
  end

  def uploaded_file(content_type, filename: "upload", bytes: "fake")
    Rack::Test::UploadedFile.new(
      StringIO.new(bytes),
      content_type,
      original_filename: filename
    )
  end

  def direct_upload_signed_id(content_type, filename:, bytes:)
    blob = ActiveStorage::Blob.create_before_direct_upload!(
      filename:,
      byte_size: bytes.bytesize,
      checksum: OpenSSL::Digest::MD5.base64digest(bytes),
      content_type:
    )
    blob.upload(StringIO.new(bytes), identify: false)
    blob.signed_id
  end
end

RSpec.configure do |config|
  config.include(UploadHelpers)
end
