"""
inference/shared/exceptions.py
Jerarquía estándar de excepciones para los servicios de inferencia DentiScan AI.
"""

class DentiScanAIException(Exception):
    """Excepción base para todos los módulos de DentiScan AI."""
    pass


class ModelLoadingError(DentiScanAIException):
    """Lanzada cuando un checkpoint falla en ser cargado o verificado criptográficamente."""
    pass


class ChecksumMismatchError(ModelLoadingError):
    """Lanzada cuando el hash SHA-256 de un checkpoint no coincide con el canónico."""
    pass


class ImageValidationError(DentiScanAIException):
    """Lanzada cuando la imagen de entrada viola las restricciones de formato, dimensión o calidad."""
    pass


class IncompatibleModalityError(ImageValidationError):
    """Lanzada cuando se envía una modalidad incorrecta (ej. radiografía a pipeline intraoral)."""
    pass


class SecurityGovernanceError(DentiScanAIException):
    """Lanzada ante violaciones de gobernanza fail-closed o manipulación de estado clínico."""
    pass
