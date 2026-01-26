import logging
import sys

LOGGING_FILE ='/var/log/argoneon.log'
FORMAT_STRING='%(asctime)s %(process)d [%(levelname)s] %(message)s'
DATE_FORMAT='%b %d %y %H:%M:%S'
#
#
#
def enableLogging( enableDebug : bool = False ):
    """
    Enable logging to both file and stdout (for systemd journal).
    This allows journalctl to capture log messages.
    """
    log_level = logging.DEBUG if enableDebug else logging.INFO
    
    # Create formatter
    formatter = logging.Formatter(FORMAT_STRING, datefmt=DATE_FORMAT)
    
    # Create root logger
    root_logger = logging.getLogger()
    root_logger.setLevel(log_level)
    
    # Remove existing handlers to avoid duplicates
    root_logger.handlers = []
    
    # File handler (for /var/log/argoneon.log)
    try:
        file_handler = logging.FileHandler(LOGGING_FILE, mode='a')
        file_handler.setLevel(log_level)
        file_handler.setFormatter(formatter)
        root_logger.addHandler(file_handler)
    except (IOError, PermissionError):
        # If we can't write to log file, continue with stdout only
        pass
    
    # Console handler (for systemd journal via stdout/stderr)
    console_handler = logging.StreamHandler(sys.stdout)
    console_handler.setLevel(log_level)
    console_handler.setFormatter(formatter)
    root_logger.addHandler(console_handler)
    
    # Also log errors to stderr
    error_handler = logging.StreamHandler(sys.stderr)
    error_handler.setLevel(logging.ERROR)
    error_handler.setFormatter(formatter)
    root_logger.addHandler(error_handler)

#
#
#
def logDebug( message ):
    logging.debug( message )

#
#
#
def logInfo( message ):
    logging.info( message )

#
#
#
def logWarning( message ):
    logging.warning( message )

#
#
#
def logError( message ):
    logging.error( message )

