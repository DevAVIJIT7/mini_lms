
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["file", "status", "previews", "assetIds"]

  static values = {
    presignUrl: String,
    completeUrlTemplate: String
  }

  async upload() {
    console.log("1. Upload method triggered")

    const files = Array.from(this.fileTarget.files)

    console.log("2. Selected files:", files)

    if (!files.length) {
      console.log("No files selected")
      return
    }

    console.log("3. Presign URL:", this.presignUrlValue)

    for (const file of files) {
      console.log("4. Starting upload:", file.name)
      await this.uploadFile(file)
    }
  }

  async uploadFile(file) {
    const preview = this.createPreview(file)

    try {
      this.statusTarget.textContent = `Preparing ${file.name}...`

      const csrfToken = document.querySelector(
        'meta[name="csrf-token"]'
      )?.content

      const presignResponse = await fetch(this.presignUrlValue, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "X-CSRF-Token": csrfToken
        },
        body: JSON.stringify({
          filename: file.name,
          content_type: file.type,
          byte_size: file.size
        })
      })

      const presignData = await presignResponse.json()

      if (!presignResponse.ok) {
        throw new Error(presignData.error || "Could not prepare upload")
      }

      this.statusTarget.textContent = `Uploading ${file.name}...`

      const uploadResponse = await fetch(presignData.upload_url, {
        method: "PUT",
        headers: {
          "Content-Type": file.type
        },
        body: file
      })

      if (!uploadResponse.ok) {
        throw new Error("S3 upload failed")
      }

      const completeUrl = this.completeUrlTemplateValue.replace(
        "ASSET_ID",
        presignData.asset_id
      )

      const completeResponse = await fetch(completeUrl, {
        method: "POST",
        headers: {
          "X-CSRF-Token": csrfToken
        }
      })

      const completeData = await completeResponse.json()

      if (!completeResponse.ok) {
        throw new Error(completeData.error || "Upload verification failed")
      }

      this.addAssetId(presignData.asset_id)
      this.markPreviewUploaded(preview, file)

      this.statusTarget.textContent = `${file.name} uploaded successfully.`
    } catch (error) {
      preview.remove()
      this.statusTarget.textContent = `Upload failed for ${file.name}: ${error.message}`
    }
  }

  createPreview(file) {
    const container = document.createElement("div")
    container.className = "rounded-lg border p-2"

    const image = document.createElement("img")
    image.src = URL.createObjectURL(file)
    image.alt = file.name
    image.className = "h-32 w-full rounded object-cover"

    const name = document.createElement("p")
    name.textContent = file.name
    name.className = "mt-2 truncate text-sm"

    const status = document.createElement("p")
    status.textContent = "Uploading..."
    status.className = "text-xs text-gray-500"

    container.append(image, name, status)
    this.previewsTarget.append(container)

    return container
  }

  markPreviewUploaded(preview, file) {
    const status = preview.querySelector("p:last-child")
    status.textContent = "Uploaded"
    status.className = "text-xs text-green-600"
  }

  addAssetId(assetId) {
    const input = document.createElement("input")
    input.type = "hidden"
    input.name = "course[asset_ids][]"
    input.value = assetId

    this.assetIdsTarget.append(input)
  }
}
